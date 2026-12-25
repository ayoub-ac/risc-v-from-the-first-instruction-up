-- observer.vhd - what riscv-formal wants to see of rv_core.
-- tools/formal.py puts the ports and the block into a copy of
-- rv_core.vhd. The block only reads, so the core is not changed.

-- [ports
rvfi_valid, rvfi_trap, rvfi_intr : out std_logic;
rvfi_halt                        : out std_logic;
rvfi_mode, rvfi_ixl              : out std_logic_vector(1 downto 0);
rvfi_order                       : out std_logic_vector(63 downto 0);
rvfi_insn                        : out word_t;
rvfi_rs1_addr, rvfi_rs2_addr     : out reg_t;
rvfi_rs1_rdata, rvfi_rs2_rdata   : out word_t;
rvfi_rd_addr                     : out reg_t;
rvfi_rd_wdata                    : out word_t;
rvfi_pc_rdata, rvfi_pc_wdata     : out word_t;
rvfi_mem_addr                    : out word_t;
rvfi_mem_rmask, rvfi_mem_wmask   : out std_logic_vector(3 downto 0);
rvfi_mem_rdata, rvfi_mem_wdata   : out word_t;
seen_mepc, seen_mtvec            : out word_t        -- for our own rules
-- ]ports

-- [block
observer : block
  type seen_t is record                        -- besides trace_t
    rs1, rs2         : reg_t;
    x, z             : word_t;                 -- the operands
    next_pc          : word_t;
    addr             : word_t;
    rmask, wmask     : std_logic_vector(3 downto 0);
    wdata, rdata     : word_t;
    first            : std_logic;              -- ... of a handler
    mepc, mtvec      : word_t;
  end record;
  signal e, m, w : seen_t;
  signal first   : std_logic := '0';
  signal x, z, x1, z1 : word_t;
  signal order   : unsigned(63 downto 0) := (others => '0');
begin
  -- [seen
  e.rs1     <= insn_e(19 downto 15) when uses_rs1(insn_e) else "00000";
  e.rs2     <= insn_e(24 downto 20) when uses_rs2(insn_e) else "00000";
  -- a multiplication sees its operands only in its first cycle
  x <= x1 when md_busy = '1' else x_e;
  z <= z1 when md_busy = '1' else z_e;
  e.x       <= x when uses_rs1(insn_e) else (others => '0');
  e.z       <= z when uses_rs2(insn_e) else (others => '0');
  e.next_pc <= target;
  -- ]seen
  e.addr    <= d_addr(31 downto 2) & "00";
  e.wmask   <= d_strb when d_valid = '1' else "0000";
  e.rmask   <= store_strb(f3, sum_e(1 downto 0))
               when (d_valid and nor d_strb) = '1' else "0000";
  e.wdata   <= d_wdata;
  e.rdata   <= (others => '0');
  e.first   <= first;
  e.mepc    <= mepc;
  e.mtvec   <= vector;

  process (clk)
  begin
    if rising_edge(clk) then
      x1 <= x;
      z1 <= z;
      if go = '1' then
        m       <= e;
        w       <= m;
        w.rdata <= d_rdata;
        if trap = '1' then
          first <= '1';
        elsif t_e.valid = '1' then
          first <= '0';
        end if;
      end if;
      if trace.valid = '1' then
        order <= order + 1;
      end if;
      if rst = '1' then
        first <= '0';
        order <= (others => '0');
      end if;
    end if;
  end process;

  rvfi_valid     <= trace.valid;
  rvfi_order     <= std_logic_vector(order);
  rvfi_insn      <= trace.insn;
  rvfi_trap      <= trace.trap;
  rvfi_intr      <= w.first;
  rvfi_halt      <= '0';
  rvfi_mode      <= "11";                     -- always machine mode
  rvfi_ixl       <= "01";                     -- always 32 bits
  rvfi_rs1_addr  <= w.rs1;
  rvfi_rs2_addr  <= w.rs2;
  rvfi_rs1_rdata <= w.x;
  rvfi_rs2_rdata <= w.z;
  rvfi_rd_addr   <= trace.rd;
  rvfi_rd_wdata  <= trace.data when trace.rd /= "00000"
                    else (others => '0');
  rvfi_pc_rdata  <= trace.pc;
  rvfi_pc_wdata  <= w.next_pc;
  rvfi_mem_addr  <= w.addr;
  rvfi_mem_rmask <= w.rmask;
  rvfi_mem_wmask <= w.wmask;
  rvfi_mem_rdata <= w.rdata;
  rvfi_mem_wdata <= w.wdata;
  seen_mepc      <= w.mepc;
  seen_mtvec     <= w.mtvec;
end block;
-- ]block
