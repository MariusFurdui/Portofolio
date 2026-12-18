library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity ifetch is
    port ( clk         : in  std_logic;
           enable      : in  std_logic;
           reset       : in  std_logic;
           jump        : in  std_logic;
           pcsrc       : in  std_logic;
           jump_addr   : in  std_logic_vector(31 downto 0);
           branch_addr : in  std_logic_vector(31 downto 0);
           jr_addr     : in  std_logic_vector(31 downto 0);
           jr_control  : in  std_logic;
           pc          : out std_logic_vector(31 downto 0);
           pc_4        : out std_logic_vector(31 downto 0);
           instruction : out std_logic_vector(31 downto 0));
end ifetch;

architecture Behavioral of ifetch is

    signal pc_reg     : std_logic_vector(31 downto 0) := X"00000000";
    signal pc_next    : std_logic_vector(31 downto 0);
    signal pc_4_int   : std_logic_vector(31 downto 0);
    signal mux_branch : std_logic_vector(31 downto 0);
    signal mux_jump   : std_logic_vector(31 downto 0);
    signal mux_jr     : std_logic_vector(31 downto 0);

    type rom_type is array(0 to 63) of std_logic_vector(31 downto 0);
signal rom : rom_type := (
    -- pozitia 0: 0x8C0A0004 | LW $t2, 4($0) | incarca N (numarul de elemente) din memorie in $t2
    0  => B"100011_00000_01010_0000000000000100",
    
    -- pozitia 1: 0x20090000 | ADDI $t1, $0, 0 | initializeaza contorul i ($t1) cu 0
    1  => B"001000_00000_01001_0000000000000000",
    
    -- pozitia 2: 0x200B0008 | ADDI $t3, $0, 8 | initializeaza adresa curenta ($t3) cu 8 (inceputul sirului)
    2  => B"001000_00000_01011_0000000000001000",
    
    -- pozitia 3: 0x20080000 | ADDI $t0, $0, 0 | initializeaza contorul de numere pozitive impare ($t0) cu 0
    3  => B"001000_00000_01000_0000000000000000",
    
    -- pozitia 4: 0x112A0019 | BEQ $t1, $t2, 25 | daca i == N, sare la sfarsit (pozitia 30)
    4  => B"000100_01001_01010_0000000000011001",
    
    -- pozitia 5: 0x00000000 | NoOP | delay slot pentru branch (ciclu 1/3)
    5  => X"00000000",
    
    -- pozitia 6: 0x00000000 | NoOP | delay slot pentru branch (ciclu 2/3)
    6  => X"00000000",
    
    -- pozitia 7: 0x00000000 | NoOP | delay slot pentru branch (ciclu 3/3)
    7  => X"00000000",
    
    -- pozitia 8: 0x8D6C0000 | LW $t4, 0($t3) | incarca elementul curent al sirului in $t4
    8  => B"100011_01011_01100_0000000000000000",
    
    -- pozitia 9: 0x00000000 | NoOP | delay slot pentru load-use hazard (ciclu 1/2)
    9  => X"00000000",
    
    -- pozitia 10: 0x00000000 | NoOP | delay slot pentru load-use hazard (ciclu 2/2)
    10 => X"00000000",
    
    -- pozitia 11: 0x0180682A | SLT $t5, $t4, $0 | seteaza $t5 = 1 daca $t4 < 0 (numar negativ)
    11 => B"000000_01100_00000_01101_00000_101010",
    
    -- pozitia 12: 0x00000000 | NoOP | delay slot pentru SLT (ciclu 1/2)
    12 => X"00000000",
    
    -- pozitia 13: 0x00000000 | NoOP | delay slot pentru SLT (ciclu 2/2)
    13 => X"00000000",
    
    -- pozitia 14: 0x15A0000B | BNE $t5, $0, 11 | daca $t5 != 0 (negativ), sare la incrementare (pozitia 26)
    14 => B"000101_01101_00000_0000000000001011",
    
    -- pozitia 15: 0x00000000 | NoOP | delay slot pentru branch (ciclu 1/3)
    15 => X"00000000",
    
    -- pozitia 16: 0x00000000 | NoOP | delay slot pentru branch (ciclu 2/3)
    16 => X"00000000",
    
    -- pozitia 17: 0x00000000 | NoOP | delay slot pentru branch (ciclu 3/3)
    17 => X"00000000",
    
    -- pozitia 18: 0x318D0001 | ANDI $t5, $t4, 1 | verifica paritatea: $t5 = $t4 AND 1
    18 => B"001100_01100_01101_0000000000000001",
    
    -- pozitia 19: 0x00000000 | NoOP | delay slot pentru ANDI (ciclu 1/2)
    19 => X"00000000",
    
    -- pozitia 20: 0x00000000 | NoOP | delay slot pentru ANDI (ciclu 2/2)
    20 => X"00000000",
    
    -- pozitia 21: 0x11A00004 | BEQ $t5, $0, 4 | daca $t5 == 0 (par), sare la incrementare (pozitia 26)
    21 => B"000100_01101_00000_0000000000000100",
    
    -- pozitia 22: 0x00000000 | NoOP | delay slot pentru branch (ciclu 1/3)
    22 => X"00000000",
    
    -- pozitia 23: 0x00000000 | NoOP | delay slot pentru branch (ciclu 2/3)
    23 => X"00000000",
    
    -- pozitia 24: 0x00000000 | NoOP | delay slot pentru branch (ciclu 3/3)
    24 => X"00000000",
    
    -- pozitia 25: 0x21080001 | ADDI $t0, $t0, 1 | incrementeaza contorul de numere pozitive impare
    25 => B"001000_01000_01000_0000000000000001",
    
    -- pozitia 26: 0x21290001 | ADDI $t1, $t1, 1 | incrementeaza contorul i
    26 => B"001000_01001_01001_0000000000000001",
    
    -- pozitia 27: 0x216B0004 | ADDI $t3, $t3, 4 | avanseaza la urmatorul element (adresa += 4)
    27 => B"001000_01011_01011_0000000000000100",
    
    -- pozitia 28: 0x08000004 | J 4 | salt neconditionat la inceputul buclei (pozitia 4)
    28 => B"000010_00000000000000000000000100",
    
    -- pozitia 29: 0x00000000 | NoOP | delay slot pentru jump (ciclu 1/3)
    29 => X"00000000",
    
    -- pozitia 30: 0xAC080000 | SW $t0, 0($0) | salveaza rezultatul (nr. de pozitive impare) in memorie[0]
    30 => B"101011_00000_01000_0000000000000000",
    
    -- pozitia 31: 0x0800001F | J 31 | bucla infinita de terminare
    31 => B"000010_00000000000000000000011111",
    
    others => X"00000000"
);

begin

    pc_4_int  <= pc_reg + 4;
    pc_4      <= pc_4_int;

    mux_branch <= branch_addr when pcsrc      = '1' else pc_4_int;
    mux_jump   <= jump_addr   when jump        = '1' else mux_branch;
    mux_jr     <= jr_addr     when jr_control  = '1' else mux_jump;

    pc_next <= mux_jr;

    process(clk, reset)
    begin
        if reset = '1' then
            pc_reg <= X"00000000";
        elsif rising_edge(clk) then
            if enable = '1' then
                pc_reg <= pc_next;
            end if;
        end if;
    end process;

    pc          <= pc_reg;
    instruction <= rom(conv_integer(pc_reg(6 downto 2)));

end Behavioral;