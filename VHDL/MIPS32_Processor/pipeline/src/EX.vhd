library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ex is
    port ( pc_4        : in  std_logic_vector(31 downto 0);
           rd1         : in  std_logic_vector(31 downto 0);
           rd2         : in  std_logic_vector(31 downto 0);
           ext_imm     : in  std_logic_vector(31 downto 0);
           sa          : in  std_logic_vector(4 downto 0);
           func        : in  std_logic_vector(5 downto 0);
           alu_op      : in  std_logic_vector(2 downto 0);
           alu_src     : in  std_logic;
           reg_dst     : in  std_logic;
           rt          : in  std_logic_vector(4 downto 0);
           rd          : in  std_logic_vector(4 downto 0);
           alu_res     : out std_logic_vector(31 downto 0);
           zero        : out std_logic;
           branch_addr : out std_logic_vector(31 downto 0);
           write_addr  : out std_logic_vector(4 downto 0));
end ex;

architecture Behavioral of ex is

    signal alu_ctrl   : std_logic_vector(2 downto 0);
    signal operand_b  : std_logic_vector(31 downto 0);
    signal alu_result : std_logic_vector(31 downto 0);

begin

    -- ALU Control
    process(alu_op, func)
    begin
        if alu_op = "010" then  -- R-type
            case func is
                when "100000" => alu_ctrl <= "010";  -- add
                when "100010" => alu_ctrl <= "110";  -- sub
                when "100100" => alu_ctrl <= "000";  -- and
                when "100101" => alu_ctrl <= "001";  -- or
                when "101010" => alu_ctrl <= "111";  -- slt
                when "000000" => alu_ctrl <= "011";  -- sll
                when "000010" => alu_ctrl <= "100";  -- srl
                when others   => alu_ctrl <= "010";
            end case;
        elsif alu_op = "000" then alu_ctrl <= "010";  -- addi/lw/sw
        elsif alu_op = "001" then alu_ctrl <= "110";  -- beq/bne (sub)
        elsif alu_op = "100" then alu_ctrl <= "000";  -- andi
        elsif alu_op = "011" then alu_ctrl <= "001";  -- ori
        else                       alu_ctrl <= "010";
        end if;
    end process;

    operand_b <= ext_imm when alu_src = '1' else rd2;

    -- ALU
    process(alu_ctrl, rd1, operand_b, sa, rd2)
    begin
        case alu_ctrl is
            when "010" => alu_result <= rd1 + operand_b;
            when "110" => alu_result <= rd1 - operand_b;
            when "000" => alu_result <= rd1 and operand_b;
            when "001" => alu_result <= rd1 or  operand_b;
            when "111" =>
                if signed(rd1) < signed(operand_b) then
                    alu_result <= X"00000001";
                else
                    alu_result <= X"00000000";
                end if;
            when "011" =>
                alu_result <= to_stdlogicvector(to_bitvector(rd2) sll conv_integer(sa));
            when "100" =>
                alu_result <= to_stdlogicvector(to_bitvector(rd2) srl conv_integer(sa));
            when others => alu_result <= X"00000000";
        end case;
    end process;

    alu_res     <= alu_result;
    zero        <= '1' when alu_result = X"00000000" else '0';
    branch_addr <= pc_4 + (ext_imm(29 downto 0) & "00");
    write_addr  <= rd when reg_dst = '1' else rt;

end Behavioral;