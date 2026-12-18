library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity test_env is
    Port ( clk : in  std_logic;
           btn : in  std_logic_vector(4 downto 0);
           sw  : in  std_logic_vector(15 downto 0);
           led : out std_logic_vector(15 downto 0);
           an  : out std_logic_vector(7 downto 0);
           cat : out std_logic_vector(6 downto 0));
end test_env;

architecture Behavioral of test_env is

    -- MPG
    signal enable     : std_logic;
    signal reset      : std_logic;
    signal btn_mpg    : std_logic_vector(4 downto 0);

    -- SSD
    signal digits     : std_logic_vector(31 downto 0);
    signal select_ssd : std_logic_vector(2 downto 0);

    -- IFetch
    signal pc_out      : std_logic_vector(31 downto 0);
    signal pc_4        : std_logic_vector(31 downto 0);
    signal instruction : std_logic_vector(31 downto 0);

    -- ID outputs
    signal rd1_id      : std_logic_vector(31 downto 0);
    signal rd2_id      : std_logic_vector(31 downto 0);
    signal ext_imm_id  : std_logic_vector(31 downto 0);
    signal rs_id       : std_logic_vector(4 downto 0);
    signal rt_id       : std_logic_vector(4 downto 0);
    signal rd_id       : std_logic_vector(4 downto 0);
    signal sa          : std_logic_vector(4 downto 0);
    signal func        : std_logic_vector(5 downto 0);

    -- UC outputs
    signal reg_write_id  : std_logic;
    signal reg_dst_id    : std_logic;
    signal ext_op_id     : std_logic;
    signal alu_src_id    : std_logic;
    signal alu_op_id     : std_logic_vector(2 downto 0);
    signal mem_write_id  : std_logic;
    signal mem_to_reg_id : std_logic;
    signal branch_id     : std_logic;
    signal bne_id        : std_logic;
    signal jump_id       : std_logic;

    -- EX outputs
    signal alu_res_ex    : std_logic_vector(31 downto 0);
    signal zero_ex       : std_logic;
    signal branch_addr_ex: std_logic_vector(31 downto 0);
    signal write_addr_ex : std_logic_vector(4 downto 0);

    -- MEM outputs
    signal mem_data_mem  : std_logic_vector(31 downto 0);

    -- WB
    signal wb_data          : std_logic_vector(31 downto 0);
    signal write_addr_wb    : std_logic_vector(4 downto 0);
    signal reg_write_wb     : std_logic;

    -- Registre Pipeline IF/ID
    signal pc_if_id    : std_logic_vector(31 downto 0) := (others => '0');
    signal instr_if_id : std_logic_vector(31 downto 0) := (others => '0');

    -- Registre Pipeline ID/EX
    signal pc_id_ex         : std_logic_vector(31 downto 0) := (others => '0');
    signal rd1_id_ex        : std_logic_vector(31 downto 0) := (others => '0');
    signal rd2_id_ex        : std_logic_vector(31 downto 0) := (others => '0');
    signal ext_imm_id_ex    : std_logic_vector(31 downto 0) := (others => '0');
    signal rs_id_ex         : std_logic_vector(4 downto 0)  := (others => '0');
    signal rt_id_ex         : std_logic_vector(4 downto 0)  := (others => '0');
    signal rd_id_ex         : std_logic_vector(4 downto 0)  := (others => '0');
    signal sa_id_ex         : std_logic_vector(4 downto 0)  := (others => '0');
    signal func_id_ex       : std_logic_vector(5 downto 0)  := (others => '0');
    signal alu_op_id_ex     : std_logic_vector(2 downto 0)  := (others => '0');
    signal alu_src_id_ex    : std_logic := '0';
    signal reg_dst_id_ex    : std_logic := '0';
    signal mem_write_id_ex  : std_logic := '0';
    signal mem_to_reg_id_ex : std_logic := '0';
    signal reg_write_id_ex  : std_logic := '0';
    signal branch_id_ex     : std_logic := '0';
    signal bne_id_ex        : std_logic := '0';
    signal jump_id_ex       : std_logic := '0';

    -- Registre Pipeline EX/MEM
    signal alu_res_ex_mem    : std_logic_vector(31 downto 0) := (others => '0');
    signal rd2_ex_mem        : std_logic_vector(31 downto 0) := (others => '0');
    signal write_addr_ex_mem : std_logic_vector(4 downto 0)  := (others => '0');
    signal mem_write_ex_mem  : std_logic := '0';
    signal mem_to_reg_ex_mem : std_logic := '0';
    signal reg_write_ex_mem  : std_logic := '0';
    signal branch_ex_mem     : std_logic := '0';
    signal bne_ex_mem        : std_logic := '0';
    signal zero_ex_mem       : std_logic := '0';
    signal branch_addr_ex_mem: std_logic_vector(31 downto 0) := (others => '0');
    signal instr_ex_mem      : std_logic_vector(31 downto 0) := (others => '0');
    signal pc_id_ex_mem      : std_logic_vector(31 downto 0) := (others => '0');

    -- Registre Pipeline MEM/WB
    signal mem_data_mem_wb   : std_logic_vector(31 downto 0) := (others => '0');
    signal alu_res_mem_wb    : std_logic_vector(31 downto 0) := (others => '0');
    signal write_addr_mem_wb : std_logic_vector(4 downto 0)  := (others => '0');
    signal mem_to_reg_mem_wb : std_logic := '0';
    signal reg_write_mem_wb  : std_logic := '0';

    -- Control
    signal pc_src_control : std_logic;
    signal jump_address   : std_logic_vector(31 downto 0);

    -- Flush pt NoOp uri
    signal flush_ifid  : std_logic;
    signal flush_idex  : std_logic;

begin

    -- Flush logic
    -- Branch se rezolva in EX/MEM
    -- Jump se rezolva in ID/EX

    pc_src_control <= (branch_ex_mem and zero_ex_mem) or
                      (bne_ex_mem    and not zero_ex_mem);

    flush_ifid <= pc_src_control or jump_id;
    flush_idex <= pc_src_control;

    -- Jump address

    jump_address <= pc_if_id(31 downto 28) & instr_if_id(25 downto 0) & "00";
    
    -- MPG

    MPG_enable: entity work.mpg port map (
        clk    => clk,
        btn    => btn(0),
        enable => btn_mpg(0)
    );
    enable <= btn_mpg(0);

    MPG_reset: entity work.mpg port map (
        clk    => clk,
        btn    => btn(1),
        enable => btn_mpg(1)
    );
    reset <= btn_mpg(1);

    -- IFetch

    IFetch: entity work.ifetch port map (
        clk         => clk,
        enable      => enable,
        reset       => reset,
        jump        => jump_id,
        pcsrc       => pc_src_control,
        jump_addr   => jump_address,
        branch_addr => branch_addr_ex_mem,
        jr_addr     => rd1_id_ex,
        jr_control  => '0',
        pc          => pc_out,
        pc_4        => pc_4,
        instruction => instruction
    );

    -- Pipeline Register IF/ID

    process(clk, reset)
    begin
        if reset = '1' then
            instr_if_id <= (others => '0');
            pc_if_id    <= (others => '0');
        elsif rising_edge(clk) then
            if enable = '1' then
                if flush_ifid = '1' then
                    instr_if_id <= X"00000000";  -- NOP
                    pc_if_id    <= X"00000000";
                else
                    instr_if_id <= instruction;
                    pc_if_id    <= pc_4;
                end if;
            end if;
        end if;
    end process;

    -- Decodare campuri instructiune

    rs_id  <= instr_if_id(25 downto 21);
    rt_id  <= instr_if_id(20 downto 16);
    rd_id  <= instr_if_id(15 downto 11);
    sa     <= instr_if_id(10 downto  6);
    func   <= instr_if_id( 5 downto  0);

    -- ID

    ID: entity work.id port map (
        clk        => clk,
        enable     => enable,
        reg_write  => reg_write_mem_wb,
        write_addr => write_addr_mem_wb,
        write_data => wb_data,
        rs         => rs_id,
        rt         => rt_id,
        rd         => rd_id,
        instr      => instr_if_id,
        ext_op     => ext_op_id,
        rd1        => rd1_id,
        rd2        => rd2_id,
        ext_imm    => ext_imm_id
    );

    -- UC

    UC: entity work.uc port map (
        Instr    => instr_if_id(31 downto 26),
        RegDst   => reg_dst_id,
        ExtOp    => ext_op_id,
        ALUSrc   => alu_src_id,
        Branch   => branch_id,
        BNE      => bne_id,
        Jump     => jump_id,
        ALUOp    => alu_op_id,
        MemWrite => mem_write_id,
        MemtoReg => mem_to_reg_id,
        RegWrite => reg_write_id
    );

    -- Pipeline Register ID/EX
    
    process(clk, reset)
    begin
        if reset = '1' then
            pc_id_ex         <= (others => '0');
            rd1_id_ex        <= (others => '0');
            rd2_id_ex        <= (others => '0');
            ext_imm_id_ex    <= (others => '0');
            rs_id_ex         <= (others => '0');
            rt_id_ex         <= (others => '0');
            rd_id_ex         <= (others => '0');
            sa_id_ex         <= (others => '0');
            func_id_ex       <= (others => '0');
            alu_op_id_ex     <= (others => '0');
            alu_src_id_ex    <= '0';
            reg_dst_id_ex    <= '0';
            mem_write_id_ex  <= '0';
            mem_to_reg_id_ex <= '0';
            reg_write_id_ex  <= '0';
            branch_id_ex     <= '0';
            bne_id_ex        <= '0';
            jump_id_ex       <= '0';
        elsif rising_edge(clk) then
            if enable = '1' then
                pc_id_ex      <= pc_if_id;
                rd1_id_ex     <= rd1_id;
                rd2_id_ex     <= rd2_id;
                ext_imm_id_ex <= ext_imm_id;
                rs_id_ex      <= rs_id;
                rt_id_ex      <= rt_id;
                rd_id_ex      <= rd_id;
                sa_id_ex      <= sa;
                func_id_ex    <= func;

                if flush_idex = '1' then
                    -- NOP efectiv
                    alu_op_id_ex     <= (others => '0');
                    alu_src_id_ex    <= '0';
                    reg_dst_id_ex    <= '0';
                    mem_write_id_ex  <= '0';
                    mem_to_reg_id_ex <= '0';
                    reg_write_id_ex  <= '0';
                    branch_id_ex     <= '0';
                    bne_id_ex        <= '0';
                    jump_id_ex       <= '0';
                else
                    alu_op_id_ex     <= alu_op_id;
                    alu_src_id_ex    <= alu_src_id;
                    reg_dst_id_ex    <= reg_dst_id;
                    mem_write_id_ex  <= mem_write_id;
                    mem_to_reg_id_ex <= mem_to_reg_id;
                    reg_write_id_ex  <= reg_write_id;
                    branch_id_ex     <= branch_id;
                    bne_id_ex        <= bne_id;
                    jump_id_ex       <= jump_id;
                end if;
            end if;
        end if;
    end process;

    -- EX

    EX: entity work.ex port map (
        pc_4        => pc_id_ex,
        rd1         => rd1_id_ex,
        rd2         => rd2_id_ex,
        ext_imm     => ext_imm_id_ex,
        sa          => sa_id_ex,
        func        => func_id_ex,
        alu_op      => alu_op_id_ex,
        alu_src     => alu_src_id_ex,
        reg_dst     => reg_dst_id_ex,
        rt          => rt_id_ex,
        rd          => rd_id_ex,
        alu_res     => alu_res_ex,
        zero        => zero_ex,
        branch_addr => branch_addr_ex,
        write_addr  => write_addr_ex
    );

    -- Pipeline Register EX/MEM
    
    process(clk, reset)
    begin
        if reset = '1' then
            alu_res_ex_mem    <= (others => '0');
            rd2_ex_mem        <= (others => '0');
            write_addr_ex_mem <= (others => '0');
            mem_write_ex_mem  <= '0';
            mem_to_reg_ex_mem <= '0';
            reg_write_ex_mem  <= '0';
            branch_ex_mem     <= '0';
            bne_ex_mem        <= '0';
            zero_ex_mem       <= '0';
            branch_addr_ex_mem<= (others => '0');
            instr_ex_mem      <= (others => '0');
            pc_id_ex_mem      <= (others => '0');
        elsif rising_edge(clk) then
            if enable = '1' then
                alu_res_ex_mem    <= alu_res_ex;
                rd2_ex_mem        <= rd2_id_ex;
                write_addr_ex_mem <= write_addr_ex;
                mem_write_ex_mem  <= mem_write_id_ex;
                mem_to_reg_ex_mem <= mem_to_reg_id_ex;
                reg_write_ex_mem  <= reg_write_id_ex;
                branch_ex_mem     <= branch_id_ex;
                bne_ex_mem        <= bne_id_ex;
                zero_ex_mem       <= zero_ex;
                branch_addr_ex_mem<= branch_addr_ex;
                instr_ex_mem      <= instr_if_id;
                pc_id_ex_mem      <= pc_id_ex;
            end if;
        end if;
    end process;

    -- MEM
    
    MEM: entity work.mem port map (
        clk        => clk,
        enable     => enable,
        mem_write  => mem_write_ex_mem,
        addr       => alu_res_ex_mem(7 downto 2),
        write_data => rd2_ex_mem,
        read_data  => mem_data_mem
    );

    -- Pipeline Register MEM/WB
    
    process(clk, reset)
    begin
        if reset = '1' then
            mem_data_mem_wb   <= (others => '0');
            alu_res_mem_wb    <= (others => '0');
            write_addr_mem_wb <= (others => '0');
            mem_to_reg_mem_wb <= '0';
            reg_write_mem_wb  <= '0';
        elsif rising_edge(clk) then
            if enable = '1' then
                mem_data_mem_wb   <= mem_data_mem;
                alu_res_mem_wb    <= alu_res_ex_mem;
                write_addr_mem_wb <= write_addr_ex_mem;
                mem_to_reg_mem_wb <= mem_to_reg_ex_mem;
                reg_write_mem_wb  <= reg_write_ex_mem;
            end if;
        end if;
    end process;

    -- WB

    wb_data      <= mem_data_mem_wb when mem_to_reg_mem_wb = '1' else alu_res_mem_wb;
    write_addr_wb <= write_addr_mem_wb;
    reg_write_wb  <= reg_write_mem_wb;

    -- SSD mux

    select_ssd <= sw(7 downto 5);

    process(select_ssd, instruction, pc_4, rd1_id, rd2_id, ext_imm_id,
            alu_res_ex, mem_data_mem, wb_data)
    begin
        case select_ssd is
            when "000"  => digits <= instruction;
            when "001"  => digits <= pc_4;
            when "010"  => digits <= rd1_id;
            when "011"  => digits <= rd2_id;
            when "100"  => digits <= ext_imm_id;
            when "101"  => digits <= alu_res_ex;
            when "110"  => digits <= mem_data_mem;
            when others => digits <= wb_data;
        end case;
    end process;

    -- LED-uri semnale de control

    led(0)           <= reg_write_id;
    led(1)           <= reg_dst_id;
    led(2)           <= ext_op_id;
    led(3)           <= alu_src_id;
    led(4)           <= mem_write_id;
    led(5)           <= mem_to_reg_id;
    led(6)           <= branch_id;
    led(7)           <= jump_id;
    led(9 downto 8)  <= alu_op_id(1 downto 0);
    led(10)          <= pc_src_control;
    led(11)          <= bne_id;
    led(15 downto 12)<= (others => '0');

    -- SSD
    
    SSD: entity work.ssd port map (
        digits => digits,
        clk    => clk,
        an     => an,
        cat    => cat
    );

end Behavioral;