library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity mem is
    port ( clk        : in  std_logic;
           enable     : in  std_logic;
           mem_write  : in  std_logic;
           addr       : in  std_logic_vector(5 downto 0);
           write_data : in  std_logic_vector(31 downto 0);
           read_data  : out std_logic_vector(31 downto 0));
end mem;

architecture Behavioral of mem is

    type ram_type is array(0 to 63) of std_logic_vector(31 downto 0);
    signal ram : ram_type := (
        -- adresa 0 (word 0): rezervata pentru rezultat (sw $t0, 0($zero)) ; 3
        0 => X"00000000",
        -- adresa 4 (word 1): N = numarul de elemente din sir
        1 => X"00000005",   -- N = 5
        -- adresa 8 (word 2): primul element al sirului
        2 => X"00000003",   -- 3  (pozitiv, impar)  -> numarat
        -- adresa 12 (word 3)
        3 => X"FFFFFFFD",   -- -3 (negativ, impar)  -> ignorat
        -- adresa 16 (word 4)
        4 => X"00000007",   -- 7  (pozitiv, impar)  -> numarat
        -- adresa 20 (word 5)
        5 => X"00000004",   -- 4  (pozitiv, par)    -> ignorat
        -- adresa 24 (word 6)
        6 => X"00000002",   -- 2  (pozitiv, impar)  -> numarat
        others => X"00000000"
    );

begin

    -- citire asincrona
    read_data <= ram(conv_integer(addr));

    -- scriere sincrona
    process(clk)
    begin
        if rising_edge(clk) then
            if enable = '1' and mem_write = '1' then
                ram(conv_integer(addr)) <= write_data;
            end if;
        end if;
    end process;

end Behavioral;