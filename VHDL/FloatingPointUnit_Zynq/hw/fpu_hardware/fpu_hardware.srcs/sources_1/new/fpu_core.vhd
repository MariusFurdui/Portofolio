library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

-- FPU IEEE 754 single precision: ADD / SUB / MUL / DIV
--   operation: "00" ADD, "01" SUB, "10" MUL, "11" DIV
--   rnd_mode : "00" nearest-even, "01" toward zero, "10" +inf, "11" -inf
--
-- Protocol (PS side):
--   1. pune operanzii, operation, rnd_mode, apoi start = '1' (si il tii)
--   2. asteapta ready = '1', citeste result + flag-uri
--   3. coboara start = '0'  -> FSM revine in IDLE, ready = '0'
--
-- Simplificare: numerele denormalizate (exp = 0) sunt tratate ca zero
-- (flush-to-zero), la intrare si la iesire (underflow -> 0 + flag_udf).

entity fpu_core is
    Port (
        clk : in STD_LOGIC;
        rst : in STD_LOGIC;

        start     : in STD_LOGIC;
        operation : in STD_LOGIC_VECTOR (1 downto 0);
        rnd_mode  : in STD_LOGIC_VECTOR (1 downto 0);

        operand_a : in STD_LOGIC_VECTOR(31 downto 0);
        operand_b : in STD_LOGIC_VECTOR(31 downto 0);

        result : out STD_LOGIC_VECTOR(31 downto 0);
        ready  : out STD_LOGIC;

        flag_nan     : out STD_LOGIC;
        flag_divzero : out STD_LOGIC;
        flag_ovf     : out STD_LOGIC;
        flag_udf     : out STD_LOGIC
    );
end fpu_core;


architecture Behavioral of fpu_core is

    constant NAN_VAL   : std_logic_vector(31 downto 0) := x"7FC00000";
    constant INF_EXP   : std_logic_vector(7 downto 0)  := "11111111";
    constant MAX_EXP   : std_logic_vector(7 downto 0)  := "11111110";
    constant ZERO_FRAC : std_logic_vector(22 downto 0) := (others => '0');
    constant MAX_FRAC  : std_logic_vector(22 downto 0) := (others => '1');
    constant ZERO31    : std_logic_vector(30 downto 0) := (others => '0');

    -- decodarea operanzilor (combinational)
    signal sign_a, sign_b : STD_LOGIC;
    signal exp_a, exp_b   : UNSIGNED(7 downto 0);
    signal frac_a, frac_b : UNSIGNED(22 downto 0);
    signal mant_a, mant_b : UNSIGNED(23 downto 0);
    signal a_zero, b_zero, a_inf, b_inf, a_nan, b_nan : STD_LOGIC;

    type state_type is (IDLE, ALIGN, EXECUTE, DIVIDE, NORMALIZE, ROUND, DONE);
    signal current_state : state_type := IDLE;

    -- registrii de lucru
    signal w_op, w_rnd          : STD_LOGIC_VECTOR(1 downto 0);
    signal w_sign_a, w_sign_b   : STD_LOGIC;     -- w_sign_b are deja semnul inversat la SUB
    signal w_sign               : STD_LOGIC;
    signal w_exp_a, w_exp_b     : UNSIGNED(7 downto 0);
    signal w_mant_a, w_mant_b   : UNSIGNED(23 downto 0);
    signal w_al_a, w_al_b       : UNSIGNED(26 downto 0);  -- 24 biti + G,R,S (add/sub)
    signal w_exp                : SIGNED(11 downto 0);    -- exponent cu semn (detectie ovf/udf)
    signal w_res                : UNSIGNED(47 downto 0);
    signal w_zero               : STD_LOGIC;

    -- impartitor iterativ (restoring)
    signal div_rem : UNSIGNED(25 downto 0);
    signal div_q   : UNSIGNED(26 downto 0);
    signal div_cnt : integer range 0 to 31 := 0;

begin

    sign_a <= operand_a(31);
    sign_b <= operand_b(31);

    exp_a  <= unsigned(operand_a(30 downto 23));
    exp_b  <= unsigned(operand_b(30 downto 23));
    frac_a <= unsigned(operand_a(22 downto 0));
    frac_b <= unsigned(operand_b(22 downto 0));

    a_zero <= '1' when exp_a = 0 else '0';                      -- denormalizatii = 0 (FTZ)
    b_zero <= '1' when exp_b = 0 else '0';
    a_inf  <= '1' when (exp_a = 255 and frac_a = 0) else '0';
    b_inf  <= '1' when (exp_b = 255 and frac_b = 0) else '0';
    a_nan  <= '1' when (exp_a = 255 and frac_a /= 0) else '0';
    b_nan  <= '1' when (exp_b = 255 and frac_b /= 0) else '0';

    mant_a <= "1" & frac_a when exp_a /= 0 else (others => '0');
    mant_b <= "1" & frac_b when exp_b /= 0 else (others => '0');

    process(clk)
        -- variabile locale (valoarea se vede imediat, in acelasi ciclu)
        variable sb, sx, zs                  : std_logic;
        variable is_special, sp_nan, sp_dz   : boolean;
        variable sp_res                      : std_logic_vector(31 downto 0);

        variable d                           : integer range 0 to 255;
        variable ext_a, ext_b, small, sh     : unsigned(26 downto 0);
        variable lost                        : std_logic;
        variable sum                         : unsigned(27 downto 0);

        variable lz                          : integer range 0 to 47;

        variable r26                         : unsigned(25 downto 0);
        variable qn                          : unsigned(26 downto 0);
        variable tmp                         : unsigned(47 downto 0);

        variable m25                         : unsigned(24 downto 0);
        variable e                           : signed(11 downto 0);
        variable g, r, s, lsb, up            : std_logic;
    begin
        if rising_edge(clk) then
            if rst = '1' then
                current_state <= IDLE;
                ready         <= '0';
                result        <= (others => '0');
                flag_nan      <= '0';
                flag_divzero  <= '0';
                flag_ovf      <= '0';
                flag_udf      <= '0';
            else
                case current_state is

                    when IDLE =>
                        ready <= '0';
                        if start = '1' then
                            -- flag-urile se sterg la fiecare operatie noua
                            flag_nan     <= '0';
                            flag_divzero <= '0';
                            flag_ovf     <= '0';
                            flag_udf     <= '0';

                            -- preluam datele (inclusiv operatia si rotunjirea)
                            w_op  <= operation;
                            w_rnd <= rnd_mode;

                            sb := sign_b;
                            if operation = "01" then
                                sb := not sign_b;          -- A - B = A + (-B)
                            end if;
                            sx := sign_a xor sign_b;

                            w_sign_a <= sign_a;
                            w_sign_b <= sb;
                            w_exp_a  <= exp_a;
                            w_exp_b  <= exp_b;
                            w_mant_a <= mant_a;
                            w_mant_b <= mant_b;

                            -- cazuri speciale
                            is_special := false;
                            sp_nan     := false;
                            sp_dz      := false;
                            sp_res     := (others => '0');

                            if a_nan = '1' or b_nan = '1' then
                                is_special := true; sp_nan := true; sp_res := NAN_VAL;
                            else
                                case operation is
                                    when "00" | "01" =>
                                        if a_inf = '1' and b_inf = '1' then
                                            is_special := true;
                                            if sign_a /= sb then
                                                sp_nan := true; sp_res := NAN_VAL;  -- inf - inf
                                            else
                                                sp_res := sign_a & INF_EXP & ZERO_FRAC;
                                            end if;
                                        elsif a_inf = '1' then
                                            is_special := true;
                                            sp_res := sign_a & INF_EXP & ZERO_FRAC;
                                        elsif b_inf = '1' then
                                            is_special := true;
                                            sp_res := sb & INF_EXP & ZERO_FRAC;
                                        elsif a_zero = '1' and b_zero = '1' then
                                            is_special := true;
                                            if sign_a = sb then
                                                zs := sign_a;
                                            elsif rnd_mode = "11" then
                                                zs := '1';
                                            else
                                                zs := '0';
                                            end if;
                                            sp_res := zs & ZERO31;
                                        elsif a_zero = '1' then
                                            is_special := true;
                                            sp_res := sb & operand_b(30 downto 0);
                                        elsif b_zero = '1' then
                                            is_special := true;
                                            sp_res := operand_a;
                                        end if;

                                    when "10" =>
                                        if (a_inf = '1' and b_zero = '1') or (a_zero = '1' and b_inf = '1') then
                                            is_special := true; sp_nan := true; sp_res := NAN_VAL;  -- 0 * inf
                                        elsif a_inf = '1' or b_inf = '1' then
                                            is_special := true;
                                            sp_res := sx & INF_EXP & ZERO_FRAC;
                                        elsif a_zero = '1' or b_zero = '1' then
                                            is_special := true;
                                            sp_res := sx & ZERO31;
                                        end if;

                                    when others =>   -- "11" DIV
                                        if (a_zero = '1' and b_zero = '1') or (a_inf = '1' and b_inf = '1') then
                                            is_special := true; sp_nan := true; sp_res := NAN_VAL;  -- 0/0, inf/inf
                                        elsif a_inf = '1' then
                                            is_special := true;
                                            sp_res := sx & INF_EXP & ZERO_FRAC;
                                        elsif b_inf = '1' then
                                            is_special := true;
                                            sp_res := sx & ZERO31;                                   -- x / inf = 0
                                        elsif b_zero = '1' then
                                            is_special := true; sp_dz := true;
                                            sp_res := sx & INF_EXP & ZERO_FRAC;                      -- x / 0 = inf
                                        elsif a_zero = '1' then
                                            is_special := true;
                                            sp_res := sx & ZERO31;                                   -- 0 / x = 0
                                        end if;
                                end case;
                            end if;

                            if is_special then
                                result <= sp_res;
                                if sp_nan then flag_nan     <= '1'; end if;
                                if sp_dz  then flag_divzero <= '1'; end if;
                                current_state <= DONE;
                            elsif operation = "00" or operation = "01" then
                                current_state <= ALIGN;
                            else
                                current_state <= EXECUTE;
                            end if;
                        end if;

                    when ALIGN =>
                        -- mantise extinse cu 3 biti: [23:0] mantisa, apoi G, R, S
                        ext_a := (others => '0');
                        ext_b := (others => '0');
                        ext_a(26 downto 3) := w_mant_a;
                        ext_b(26 downto 3) := w_mant_b;

                        if w_exp_a >= w_exp_b then
                            d     := to_integer(w_exp_a - w_exp_b);
                            small := ext_b;
                            w_exp <= signed(resize(w_exp_a, 12));
                        else
                            d     := to_integer(w_exp_b - w_exp_a);
                            small := ext_a;
                            w_exp <= signed(resize(w_exp_b, 12));
                        end if;

                        -- shiftare dreapta cu sticky (OR intre toti bitii pierduti)
                        if d >= 27 then
                            sh   := (others => '0');
                            lost := '1';
                        else
                            sh   := shift_right(small, d);
                            lost := '0';
                            for i in 0 to 26 loop
                                if i < d and small(i) = '1' then
                                    lost := '1';
                                end if;
                            end loop;
                        end if;
                        sh(0) := sh(0) or lost;

                        if w_exp_a >= w_exp_b then
                            w_al_a <= ext_a;
                            w_al_b <= sh;
                        else
                            w_al_a <= sh;
                            w_al_b <= ext_b;
                        end if;

                        current_state <= EXECUTE;

                    when EXECUTE =>
                        if w_op = "00" or w_op = "01" then
                            -- ADD / SUB (semnul lui B este deja ajustat pentru SUB)
                            if w_sign_a = w_sign_b then
                                sum    := resize(w_al_a, 28) + resize(w_al_b, 28);
                                w_sign <= w_sign_a;
                            elsif w_al_a >= w_al_b then
                                sum    := resize(w_al_a, 28) - resize(w_al_b, 28);
                                w_sign <= w_sign_a;
                            else
                                sum    := resize(w_al_b, 28) - resize(w_al_a, 28);
                                w_sign <= w_sign_b;
                            end if;
                            -- bitul 27 al sumei -> bitul 47 din w_res
                            w_res(47 downto 20) <= sum;
                            w_res(19 downto 0)  <= (others => '0');
                            current_state <= NORMALIZE;

                        elsif w_op = "10" then
                            -- MUL
                            w_sign <= w_sign_a xor w_sign_b;
                            w_exp  <= signed(resize(w_exp_a, 12)) + signed(resize(w_exp_b, 12)) - 127;
                            w_res  <= w_mant_a * w_mant_b;               -- 24x24 = 48 biti, exact
                            current_state <= NORMALIZE;

                        else
                            -- DIV: initializare impartitor iterativ
                            w_sign  <= w_sign_a xor w_sign_b;
                            w_exp   <= signed(resize(w_exp_a, 12)) - signed(resize(w_exp_b, 12)) + 126;
                            div_rem <= resize(w_mant_a, 26);
                            div_q   <= (others => '0');
                            div_cnt <= 0;
                            current_state <= DIVIDE;
                        end if;

                    when DIVIDE =>
                        -- 27 iteratii shift-subtract: q = floor(ma * 2^26 / mb)
                        r26 := div_rem;
                        if r26 >= resize(w_mant_b, 26) then
                            r26 := r26 - resize(w_mant_b, 26);
                            qn  := div_q(25 downto 0) & '1';
                        else
                            qn  := div_q(25 downto 0) & '0';
                        end if;
                        div_q   <= qn;
                        div_rem <= r26(24 downto 0) & '0';

                        if div_cnt = 26 then
                            tmp := (others => '0');
                            tmp(47 downto 21) := qn;
                            if r26 /= 0 then
                                tmp(0) := '1';                 -- sticky din restul nenul
                            end if;
                            w_res <= tmp;
                            current_state <= NORMALIZE;
                        else
                            div_cnt <= div_cnt + 1;
                        end if;

                    when NORMALIZE =>
                        if w_res = 0 then
                            -- rezultat exact zero (ex. x - x)
                            w_zero <= '1';
                            if w_rnd = "11" then w_sign <= '1'; else w_sign <= '0'; end if;
                            current_state <= ROUND;
                        else
                            w_zero <= '0';
                            -- Leading Zero Detector
                            lz := 0;
                            for i in 47 downto 0 loop
                                if w_res(i) = '1' then
                                    lz := 47 - i;
                                    exit;
                                end if;
                            end loop;
                            w_res <= shift_left(w_res, lz);
                            -- bitul 46 = pozitia "normala" (exponent neschimbat)
                            w_exp <= w_exp + 1 - to_signed(lz, 12);
                            current_state <= ROUND;
                        end if;

                    when ROUND =>
                        if w_zero = '1' then
                            result <= w_sign & ZERO31;
                        else
                            -- w_res(47) = bitul implicit (1)
                            -- w_res(46 downto 24) = fractia (23 biti)
                            -- G = bit 23, R = bit 22, S = OR(bits 21..0)
                            e   := w_exp;
                            m25 := '0' & w_res(47 downto 24);
                            g   := w_res(23);
                            r   := w_res(22);
                            if w_res(21 downto 0) /= 0 then s := '1'; else s := '0'; end if;
                            lsb := w_res(24);

                            case w_rnd is
                                when "00"   => up := g and (r or s or lsb);              -- nearest, ties to even
                                when "01"   => up := '0';                                -- toward zero
                                when "10"   => up := (not w_sign) and (g or r or s);     -- toward +inf
                                when others => up := w_sign and (g or r or s);           -- toward -inf
                            end case;

                            if up = '1' then
                                m25 := m25 + 1;
                                if m25(24) = '1' then          -- carry: 1.111..1 -> 10.000..0
                                    m25 := shift_right(m25, 1);
                                    e   := e + 1;
                                end if;
                            end if;

                            if e >= 255 then
                                -- OVERFLOW
                                flag_ovf <= '1';
                                if (w_rnd = "00") or (w_rnd = "10" and w_sign = '0')
                                                  or (w_rnd = "11" and w_sign = '1') then
                                    result <= w_sign & INF_EXP & ZERO_FRAC;
                                else
                                    result <= w_sign & MAX_EXP & MAX_FRAC;   -- cel mai mare finit
                                end if;
                            elsif e <= 0 then
                                -- UNDERFLOW (flush to zero)
                                flag_udf <= '1';
                                result   <= w_sign & ZERO31;
                            else
                                result <= w_sign & std_logic_vector(e(7 downto 0))
                                                 & std_logic_vector(m25(22 downto 0));
                            end if;
                        end if;
                        current_state <= DONE;

                    when DONE =>
                        ready <= '1';
                        -- ready ramane '1' pana cand PS-ul coboara start
                        if start = '0' then
                            current_state <= IDLE;
                        end if;

                    when others =>
                        current_state <= IDLE;

                end case;
            end if;
        end if;
    end process;

end Behavioral;