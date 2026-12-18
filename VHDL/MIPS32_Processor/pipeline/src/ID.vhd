library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity id is
    port ( clk        : in  std_logic;
           enable     : in  std_logic;
           reg_write  : in  std_logic;
           write_addr : in  std_logic_vector(4 downto 0);
           write_data : in  std_logic_vector(31 downto 0);
           rs         : in  std_logic_vector(4 downto 0);
           rt         : in  std_logic_vector(4 downto 0);
           rd         : in  std_logic_vector(4 downto 0);
           instr      : in  std_logic_vector(31 downto 0);
           ext_op     : in  std_logic;
           rd1        : out std_logic_vector(31 downto 0);
           rd2        : out std_logic_vector(31 downto 0);
           ext_imm    : out std_logic_vector(31 downto 0));
end id;

architecture Behavioral of id is

    type rf_type is array(0 to 31) of std_logic_vector(31 downto 0);
    signal rf : rf_type := (others => X"00000000");

begin

    -- citire asincrona
    rd1 <= rf(conv_integer(rs));
    rd2 <= rf(conv_integer(rt));

    -- extindere semn / zero
    ext_imm(15 downto 0)  <= instr(15 downto 0);
    ext_imm(31 downto 16) <= (others => instr(15)) when ext_op = '1'
                              else (others => '0');

    -- scriere sincrona
    process(clk)
    begin
        if falling_edge(clk) then
            if enable = '1' and reg_write = '1' then
                rf(conv_integer(write_addr)) <= write_data;
            end if;
        end if;
    end process;

end Behavioral;