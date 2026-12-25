library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- One instruction per clock cycle: both memories answer in the same cycle.
entity rv_single is
  generic (RESET_PC : word_t := (others => '0'));
  port (
    clk, rst   : in  std_logic;
    imem_addr  : out word_t;
    imem_data  : in  word_t;
    dmem_addr  : out word_t;
    dmem_wdata : out word_t;
    dmem_strb  : out std_logic_vector(3 downto 0);
    dmem_rdata : in  word_t;
    trace      : out trace_t
  );
end entity;

architecture rtl of rv_single is
  -- [state
  type regs_t is array (0 to 31) of word_t;
  signal regs : regs_t := (others => (others => '0'));
  signal pc   : word_t := RESET_PC;
  -- ]state
  signal insn, imm, rs1, rs2, a, b, y, pc4, next_pc, rd_data : word_t;
  signal c     : ctl_t;
  signal taken : std_logic;
  signal ok    : std_logic;                  -- a legal instruction
  signal strb  : std_logic_vector(3 downto 0);
  alias f3 : std_logic_vector(2 downto 0) is insn(14 downto 12);
begin
  -- [fetch
  imem_addr <= pc;
  insn      <= imem_data;
  c         <= decode(insn, false, false);
  ok        <= not c.illegal;
  imm       <= immediate(insn);
  -- ]fetch

  -- [execute
  rs1 <= regs(to_integer(unsigned(insn(19 downto 15))));
  rs2 <= regs(to_integer(unsigned(insn(24 downto 20))));

  with c.a_sel select a <=
    rs1             when A_RS1,
    pc              when A_PC,
    (others => '0') when A_ZERO;
  b <= imm when c.b_imm = '1' else rs2;
  y <= alu(c.alu, a, b);
  -- ]execute

  -- [next
  pc4     <= std_logic_vector(unsigned(pc) + 4);
  taken   <= ok and (c.jump or (c.branch and condition(f3, rs1, rs2)));
  next_pc <= y(31 downto 1) & '0' when taken = '1' else pc4;
  -- ]next

  -- [memory
  strb       <= store_strb(f3, y(1 downto 0)) when (c.store and ok) = '1'
                else "0000";
  dmem_addr  <= y;
  dmem_strb  <= strb;
  dmem_wdata <= store_data(f3, rs2);

  with c.wb select rd_data <=
    pc4                                      when WB_PC4,
    load_data(f3, y(1 downto 0), dmem_rdata) when WB_MEM,
    y                                        when others;
  -- ]memory

  -- [clock
  process (clk)
  begin
    if rising_edge(clk) then
      pc <= next_pc;
      if (c.rd_we and ok) = '1' and insn(11 downto 7) /= "00000" then
        regs(to_integer(unsigned(insn(11 downto 7)))) <= rd_data;
      end if;
      if rst = '1' then
        pc <= RESET_PC;
      end if;
    end if;
  end process;
  -- ]clock

  trace <= (valid => not rst, pc => pc, insn => insn,
            rd => insn(11 downto 7) and (4 downto 0 => c.rd_we and ok),
            data => rd_data, strb => strb, addr => y,
            wdata => store_data(f3, rs2), trap => c.illegal);
end architecture;
