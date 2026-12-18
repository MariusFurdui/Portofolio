library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity mips_pipeline_tb is
end mips_pipeline_tb;

architecture Behavioral of mips_pipeline_tb is

    signal clk  : std_logic := '0';
    signal btn  : std_logic_vector(4 downto 0) := (others => '0');
    signal sw   : std_logic_vector(15 downto 0) := (others => '0');
    signal led  : std_logic_vector(15 downto 0);
    signal an   : std_logic_vector(7 downto 0);
    signal cat  : std_logic_vector(6 downto 0);

    constant CLK_PERIOD : time := 10 ns;

begin

    UUT: entity work.test_env
        port map (
            clk => clk,
            btn => btn,
            sw  => sw,
            led => led,
            an  => an,
            cat => cat
        );

    clk_process : process
    begin
        clk <= '0'; wait for CLK_PERIOD/2;
        clk <= '1'; wait for CLK_PERIOD/2;
    end process;

    stim_proc: process
    begin
        btn(1) <= '1';
        wait for 20 ns;
        btn(1) <= '0';
        
        sw(7 downto 5) <= "111";
        
        report "Simularea a pornit";

        wait for 3000 ns;

        report "Simulare finalizata";
        wait;
    end process;

end Behavioral;