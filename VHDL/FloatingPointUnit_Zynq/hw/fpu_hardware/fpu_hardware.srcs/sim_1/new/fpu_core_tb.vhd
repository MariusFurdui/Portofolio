library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity fpu_core_tb is
end fpu_core_tb;

architecture Behavioral of fpu_core_tb is

    component fpu_core
    Port (
        clk          : in  STD_LOGIC;
        rst          : in  STD_LOGIC;
        start        : in  STD_LOGIC;
        operation    : in  STD_LOGIC_VECTOR (1 downto 0);
        rnd_mode     : in  STD_LOGIC_VECTOR (1 downto 0);
        operand_a    : in  STD_LOGIC_VECTOR (31 downto 0);
        operand_b    : in  STD_LOGIC_VECTOR (31 downto 0);
        result       : out STD_LOGIC_VECTOR (31 downto 0);
        ready        : out STD_LOGIC;
        flag_nan     : out STD_LOGIC;
        flag_divzero : out STD_LOGIC;
        flag_ovf     : out STD_LOGIC;
        flag_udf     : out STD_LOGIC
    );
    end component;

    signal clk       : std_logic := '0';
    signal rst       : std_logic := '0';
    signal start     : std_logic := '0';
    signal operation : std_logic_vector(1 downto 0) := "00";
    signal rnd_mode  : std_logic_vector(1 downto 0) := "00";
    signal operand_a : std_logic_vector(31 downto 0) := (others => '0');
    signal operand_b : std_logic_vector(31 downto 0) := (others => '0');

    signal result : std_logic_vector(31 downto 0);
    signal ready  : std_logic;
    signal flag_nan, flag_divzero, flag_ovf, flag_udf : std_logic;

    constant clk_period : time := 10 ns;

    function to_hex(v : std_logic_vector(31 downto 0)) return string is
        variable res  : string(1 to 8);
        variable nib  : std_logic_vector(3 downto 0);
        constant hexc : string(1 to 16) := "0123456789ABCDEF";
    begin
        for i in 0 to 7 loop
            nib := v(31 - 4*i downto 28 - 4*i);
            res(i+1) := hexc(to_integer(unsigned(nib)) + 1);
        end loop;
        return res;
    end function;

begin

    uut: fpu_core PORT MAP (
        clk => clk, rst => rst, start => start,
        operation => operation, rnd_mode => rnd_mode,
        operand_a => operand_a, operand_b => operand_b,
        result => result, ready => ready,
        flag_nan => flag_nan, flag_divzero => flag_divzero,
        flag_ovf => flag_ovf, flag_udf => flag_udf
    );

    clk_process : process
    begin
        clk <= '0'; wait for clk_period/2;
        clk <= '1'; wait for clk_period/2;
    end process;

    stim_proc : process
        variable errors : integer := 0;
        variable total  : integer := 0;

        -- exp_fl = (nan, divzero, ovf, udf)
        procedure check(
            name    : string;
            op      : std_logic_vector(1 downto 0);
            rm      : std_logic_vector(1 downto 0);
            a       : std_logic_vector(31 downto 0);
            b       : std_logic_vector(31 downto 0);
            exp_res : std_logic_vector(31 downto 0);
            exp_fl  : std_logic_vector(3 downto 0)) is
        begin
            total := total + 1;
            operand_a <= a;
            operand_b <= b;
            operation <= op;
            rnd_mode  <= rm;
            wait until rising_edge(clk);
            start <= '1';                         -- tinut sus pana la ready (ca PS-ul)

            wait until ready = '1' for 5 us;
            if ready /= '1' then
                errors := errors + 1;
                report "TIMEOUT: " & name severity error;
                start <= '0';
                wait for 100 ns;
                return;
            end if;
            wait for 1 ns;

            if result /= exp_res then
                errors := errors + 1;
                report "FAIL " & name & ": result=" & to_hex(result) &
                       " expected=" & to_hex(exp_res) severity error;
            end if;
            if (flag_nan & flag_divzero & flag_ovf & flag_udf) /= exp_fl then
                errors := errors + 1;
                report "FAIL " & name & ": flags(nan,dz,ovf,udf)=" &
                       std_logic'image(flag_nan) & std_logic'image(flag_divzero) &
                       std_logic'image(flag_ovf) & std_logic'image(flag_udf) severity error;
            end if;

            start <= '0';
            wait until ready = '0' for 1 us;
            wait until rising_edge(clk);
            wait until rising_edge(clk);
        end procedure;

    begin
        rst <= '1';
        wait for 50 ns;
        rst <= '0';
        wait for clk_period * 2;

        -- ADD / SUB
        check("ADD 2+3",        "00","00", x"40000000", x"40400000", x"40A00000", "0000");
        check("SUB 3-2",        "01","00", x"40400000", x"40000000", x"3F800000", "0000");
        check("SUB 2-3",        "01","00", x"40000000", x"40400000", x"BF800000", "0000");
        check("ADD -2+3",       "00","00", x"C0000000", x"40400000", x"3F800000", "0000");
        check("ADD 0.1+0.2",    "00","00", x"3DCCCCCD", x"3E4CCCCD", x"3E99999A", "0000");
        check("ADD 0+3",        "00","00", x"00000000", x"40400000", x"40400000", "0000");
        check("SUB 0-3",        "01","00", x"00000000", x"40400000", x"C0400000", "0000");
        check("SUB cancel",     "01","00", x"3F800001", x"3F800000", x"34000000", "0000");
        check("SUB x-x RNE",    "01","00", x"40A00000", x"40A00000", x"00000000", "0000");
        check("SUB x-x -INF",   "01","11", x"40A00000", x"40A00000", x"80000000", "0000");

        -- ROTUNJIRI (ADD)
        check("tie -> even",    "00","00", x"3F800000", x"33800000", x"3F800000", "0000");
        check("tie -> odd up",  "00","00", x"3F800001", x"33800000", x"3F800002", "0000");
        check("above tie",      "00","00", x"3F800000", x"33C00000", x"3F800001", "0000");
        check("above tie RTZ",  "00","01", x"3F800000", x"33C00000", x"3F800000", "0000");
        check("tie +INF",       "00","10", x"3F800000", x"33800000", x"3F800001", "0000");
        check("sticky RNE",     "00","00", x"3F800000", x"21800000", x"3F800000", "0000");
        check("sticky +INF",    "00","10", x"3F800000", x"21800000", x"3F800001", "0000");
        check("sticky -INF pos","00","11", x"3F800000", x"21800000", x"3F800000", "0000");
        check("sticky -INF neg","01","11", x"BF800000", x"21800000", x"BF800001", "0000");
        check("carry on round", "00","00", x"3FFFFFFF", x"33800000", x"40000000", "0000");

        -- MUL
        check("MUL 2*3",        "10","00", x"40000000", x"40400000", x"40C00000", "0000");
        check("MUL -2*3",       "10","00", x"C0000000", x"40400000", x"C0C00000", "0000");
        check("MUL 1.0000001^2","10","00", x"3F800001", x"3F800001", x"3F800002", "0000");

        -- DIV
        check("DIV 3/2",        "11","00", x"40400000", x"40000000", x"3FC00000", "0000");
        check("DIV 10/4",       "11","00", x"41200000", x"40800000", x"40200000", "0000");
        check("DIV 1/3 RNE",    "11","00", x"3F800000", x"40400000", x"3EAAAAAB", "0000");
        check("DIV 1/3 RTZ",    "11","01", x"3F800000", x"40400000", x"3EAAAAAA", "0000");
        check("DIV 1/3 +INF",   "11","10", x"3F800000", x"40400000", x"3EAAAAAB", "0000");
        check("DIV 1/3 -INF",   "11","11", x"3F800000", x"40400000", x"3EAAAAAA", "0000");
        check("DIV 1/10",       "11","00", x"3F800000", x"41200000", x"3DCCCCCD", "0000");

        -- CAZURI SPECIALE
        check("DIV 1/0",        "11","00", x"3F800000", x"00000000", x"7F800000", "0100");
        check("DIV -1/0",       "11","00", x"BF800000", x"00000000", x"FF800000", "0100");
        check("DIV 0/0",        "11","00", x"00000000", x"00000000", x"7FC00000", "1000");
        check("DIV inf/inf",    "11","00", x"7F800000", x"7F800000", x"7FC00000", "1000");
        check("DIV 5/inf",      "11","00", x"40A00000", x"7F800000", x"00000000", "0000");
        check("SUB inf-inf",    "01","00", x"7F800000", x"7F800000", x"7FC00000", "1000");
        check("ADD inf+1",      "00","00", x"7F800000", x"3F800000", x"7F800000", "0000");
        check("MUL 0*inf",      "10","00", x"00000000", x"7F800000", x"7FC00000", "1000");
        check("MUL NaN*3",      "10","00", x"7FC00000", x"40400000", x"7FC00000", "1000");

        -- OVERFLOW / UNDERFLOW
        check("MUL ovf RNE",    "10","00", x"7F7FFFFF", x"40000000", x"7F800000", "0010");
        check("MUL ovf RTZ",    "10","01", x"7F7FFFFF", x"40000000", x"7F7FFFFF", "0010");
        check("MUL udf",        "10","00", x"00800000", x"3F000000", x"00000000", "0001");

        report "Teste rulate: " & integer'image(total) &
               ", erori: " & integer'image(errors);
        if errors = 0 then
            report "TOATE TESTELE AU TRECUT" severity note;
        else
            report "EXISTA TESTE PICATE" severity failure;
        end if;

        wait;
    end process;

end Behavioral;