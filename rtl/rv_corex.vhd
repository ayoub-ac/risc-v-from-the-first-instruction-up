library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- rv_core with a port for a circuit of your own: the instructions with
-- the opcode custom-0 give it two registers and take one result.
entity rv_corex is
  generic (
    RESET_PC : word_t  := (others => '0');
    M_EXT    : boolean := true;
    ZICSR    : boolean := true;
    PREDICT  : boolean := true
  );
  port (
    clk, rst : in  std_logic;
    -- [buses
    -- instructions: an address now, the word in the next cycle
    i_en     : out std_logic;
    i_addr   : out word_t;
    i_rdata  : in  word_t;
    i_ready  : in  std_logic;
    -- data: a request now, the answer in the next cycle or later;
    -- a request counts at an edge at which d_ready is 1
    d_valid  : out std_logic;
    d_addr   : out word_t;
    d_strb   : out std_logic_vector(3 downto 0);    -- 0: read
    d_wdata  : out word_t;
    d_rdata  : in  word_t;
    d_ready  : in  std_logic;
    -- ]buses
    -- [port
    -- custom-0: x_start is 1 for one cycle, and only then x_a and x_b
    -- are valid. The result must come at least one cycle later. It is
    -- taken at an edge at which x_done and x_take are 1.
    x_start  : out std_logic;
    x_f3     : out std_logic_vector(2 downto 0);
    x_a, x_b : out word_t;
    x_take   : out std_logic;
    x_done   : in  std_logic;
    x_result : in  word_t;
    -- ]port
    irq      : in  std_logic_vector(2 downto 0);    -- external, timer, soft
    trace    : out trace_t
  );
end entity;

architecture rtl of rv_corex is
  attribute keep : string;                     -- no sharing of adders
  type regs_t is array (0 to 31) of word_t;
  signal regs : regs_t := (others => (others => '0'));

  -- [stages
  -- fetch and decode
  signal pc_f    : word_t := RESET_PC;
  signal pc_d    : word_t := (others => '0');
  signal pc4_f, pc4_d : word_t := (others => '0');
  signal valid_d : std_logic := '0';
  attribute keep of pc4_f : signal is "true";
  -- execute
  type fwd_t is (REG, FROM_M, FROM_W);
  signal pc_e, pc4_e, insn_e, imm_e, r1_e, r2_e : word_t := (others => '0');
  signal valid_e, pred_e : std_logic := '0';
  signal c_e    : ctl_t := decode(NOP, false, false);
  signal f1_e, f2_e : fwd_t := REG;            -- rs1 and rs2
  signal ra_e, rb_e : word_t := (others => '0');
  signal fa_e, fb_e : fwd_t := REG;            -- the operands of the ALU
  -- memory
  signal res_m  : word_t := (others => '0');
  signal target_m : word_t := (others => '0');
  signal jump_m   : std_logic := '0';              -- wrong way: turn back
  signal trap_m   : std_logic := '0';
  signal cause_m  : std_logic_vector(4 downto 0) := (others => '0');
  signal pc_m, tval_m : word_t := (others => '0');
  signal valid_m, we_m, load_m, mem_m : std_logic := '0';
  signal rd_m   : reg_t := (others => '0');
  signal f3_m   : std_logic_vector(2 downto 0) := "000";
  -- write back
  signal data_w : word_t := (others => '0');
  signal we_w   : std_logic := '0';
  signal rd_w   : reg_t := (others => '0');
  -- ]stages

  signal go, hold_d, hold_e, hazard, guess, redirect, live_e : std_logic;
  signal insn, imm_d, guess_pc, target    : word_t;
  signal c_d : ctl_t;
  signal own_d, own_e, unit_start, unit_done : std_logic := '0';
  signal unit_result : word_t;
  signal a_e, b_e, x_e, z_e, y_e, sum_e, res_e, wb_m : word_t;
  signal taken, trap, take_irq, exc, mret, mis : std_logic;
  signal cause : std_logic_vector(4 downto 0);
  signal tval  : word_t;
  signal strb  : std_logic_vector(3 downto 0);
  signal md_start, md_done, md_busy : std_logic := '0';
  signal md_result, csr_rdata, csr_src, vector, mepc : word_t;
  signal csr_bad, csr_en, csr_writes, irq_req, retire : std_logic;
  signal irq_cause : std_logic_vector(4 downto 0);
  signal t_e, t_m, t_w : trace_t;
  alias f3 : std_logic_vector(2 downto 0) is insn_e(14 downto 12);
begin
  -- [go
  -- The memory stage waits for an answer: everything waits.
  go <= d_ready or not mem_m;
  -- ]go
  -- An instruction behind a jump does nothing.
  live_e <= valid_e and not jump_m;

  ------------------------------------------------------------- decode
  -- [decode
  insn  <= i_rdata;
  imm_d <= immediate(insn);
  -- ]decode

  -- [own
  own_d <= insn(6 downto 0) ?= "0001011";      -- custom-0
  process (all)
  begin
    c_d <= decode(insn, M_EXT, ZICSR);
    if own_d = '1' then
      c_d.illegal <= '0';
      c_d.rd_we   <= '1';
      c_d.muldiv  <= '1';                      -- wait for a unit ...
      c_d.wb      <= WB_MUL;                   -- ... and take its result
    end if;
  end process;
  -- ]own

  -- [hazard
  hazard <= '1' when valid_e = '1' and c_e.load = '1'
                 and ((uses_rs1(insn) and insn(19 downto 15) = rd(insn_e))
                   or ((uses_rs2(insn) or own_d = '1')
                       and insn(24 downto 20) = rd(insn_e)))
            else '0';
  hold_d <= hazard or hold_e;
  -- ]hazard

  -- [guess
  guess <= valid_d and i_ready and not hold_d
           and ((insn(6) and insn(5) and insn(3))                 -- jal
             or (insn(6) and insn(5) and not insn(4) and not insn(2)
                 and insn(31)))                    -- a branch backward
           when PREDICT else '0';
  guess_pc <= std_logic_vector(unsigned(pc_d) + unsigned(imm_d));
  -- ]guess

  -- [fetch
  i_addr <= pc_f;
  pc4_f  <= std_logic_vector(unsigned(pc_f) + 4);
  i_en   <= go and i_ready and not hold_d;

  process (clk)
  begin
    if rising_edge(clk) then
      if go = '1' then
        if jump_m = '1' then                   -- all three are wrong
          pc_f    <= vector when trap_m = '1' else target_m;
          valid_d <= '0';
        elsif i_ready = '1' and hold_d = '0' then
          pc_d    <= pc_f;
          pc4_d   <= pc4_f;
          pc_f    <= guess_pc when guess = '1'
                     else pc4_f;
          valid_d <= not guess;
        end if;
      end if;
      if rst = '1' then
        pc_f    <= RESET_PC;
        valid_d <= '0';
      end if;
    end if;
  end process;
  -- ]fetch

  -- [toexecute
  process (clk)
    impure function reg(n : reg_t) return word_t is
    begin                                      -- written in this cycle
      if we_w = '1' and rd_w = n then return data_w; end if;
      return regs(to_integer(unsigned(n)));
    end function;

    impure function source(n : reg_t) return fwd_t is
    begin                                      -- where it will be next
      if valid_e = '1' and c_e.rd_we = '1' and rd(insn_e) = n
         and n /= "00000" then return FROM_M; end if;
      if valid_m = '1' and we_m = '1' and rd_m = n then
        return FROM_W;
      end if;
      return REG;
    end function;
  begin
    if rising_edge(clk) then
      if go = '1' and hold_e = '0' then
        pc_e    <= pc_d;
        pc4_e   <= pc4_d;
        insn_e  <= insn;
        c_e     <= c_d;
        own_e   <= own_d;
        imm_e   <= imm_d;
        pred_e  <= guess;
        r1_e    <= reg(insn(19 downto 15));
        r2_e    <= reg(insn(24 downto 20));
        f1_e    <= source(insn(19 downto 15));
        f2_e    <= source(insn(24 downto 20));
        fa_e    <= REG;
        fb_e    <= REG;
        case c_d.a_sel is
          when A_RS1  => ra_e <= reg(insn(19 downto 15));
                         fa_e <= source(insn(19 downto 15));
          when A_PC   => ra_e <= pc_d;
          when A_ZERO => ra_e <= (others => '0');
        end case;
        if c_d.b_imm = '1' then
          rb_e  <= imm_d;
        else
          rb_e  <= reg(insn(24 downto 20));
          fb_e  <= source(insn(24 downto 20));
        end if;
        valid_e <= valid_d and i_ready and not hazard and not jump_m;
      end if;
      if rst = '1' then
        valid_e <= '0';
      end if;
    end if;
  end process;
  -- ]toexecute

  ------------------------------------------------------------ execute
  -- [forward
  with f1_e select x_e <=
    res_m when FROM_M, data_w when FROM_W, r1_e when REG;
  with f2_e select z_e <=
    res_m when FROM_M, data_w when FROM_W, r2_e when REG;
  -- ]forward

  -- [alu
  with fa_e select a_e <=
    res_m when FROM_M, data_w when FROM_W, ra_e when REG;
  with fb_e select b_e <=
    res_m when FROM_M, data_w when FROM_W, rb_e when REG;
  u_alu : entity work.rv_alu port map (c_e.alu, a_e, b_e, y_e);
  sum_e <= std_logic_vector(unsigned(a_e) + unsigned(imm_e));  -- addresses

  with c_e.wb select res_e <=
    pc4_e     when WB_PC4,
    unit_result when WB_MUL,
    csr_rdata when WB_CSR,
    y_e       when others;
  -- ]alu

  -- [redirect
  taken    <= c_e.jump or (c_e.branch and condition(f3, x_e, z_e));
  redirect <= live_e and (trap or mret or (taken xor pred_e));
  target   <= mepc   when mret = '1' else
              sum_e(31 downto 1) & '0' when taken = '1' else
              pc4_e;
  -- ]redirect

  -- [traps
  process (all)
  begin
    exc   <= '1';
    cause <= "00010";                          -- 2: illegal instruction
    tval  <= insn_e;
    if c_e.illegal = '1' then
      null;
    elsif c_e.system = '1' then
      if insn_e = x"00000073" then
        cause <= "01011";                      -- 11: ecall
        tval  <= (others => '0');
      elsif insn_e = x"00100073" then
        cause <= "00011";                      -- 3: ebreak
        tval  <= (others => '0');
      elsif insn_e = MRET_INSN or insn_e = WFI_INSN
            or (f3(1 downto 0) /= "00" and csr_bad = '0') then
        exc <= '0';
      end if;
    elsif (c_e.load or c_e.store) = '1'
          and mis = '1' then
      cause <= "00100" when c_e.load = '1' else "00110";      -- 4 and 6
      tval  <= sum_e;
    elsif taken = '1' and sum_e(1) = '1' then
      cause <= "00000";                        -- 0: target address
      tval  <= sum_e(31 downto 1) & '0';
    else
      exc   <= '0';
    end if;
    if take_irq = '1' then
      cause <= irq_cause;
      tval  <= (others => '0');
    end if;
  end process;

  -- [trapnow
  mis      <= misaligned(f3, sum_e(1 downto 0));
  take_irq <= live_e and irq_req and not c_e.muldiv when ZICSR else '0';
  trap     <= live_e and (exc or take_irq);
  mret     <= live_e and not trap when insn_e = MRET_INSN and ZICSR
              else '0';
  -- ]trapnow
  -- ]traps

  -- [request
  strb    <= store_strb(f3, sum_e(1 downto 0)) when c_e.store = '1'
             else "0000";
  d_valid <= live_e and (c_e.load or c_e.store)
             and not mis and not take_irq and not c_e.illegal;
  d_addr  <= sum_e;
  d_strb  <= strb;
  d_wdata <= store_data(f3, z_e);
  -- ]request

  g_md : if M_EXT generate
    -- [muldiv
    unit_start  <= live_e and c_e.muldiv and not md_busy and go;
    unit_done   <= x_done when own_e = '1' else md_done;
    unit_result <= x_result when own_e = '1' else md_result;
    hold_e      <= live_e and c_e.muldiv and not unit_done;
    md_start    <= unit_start and not own_e;
    x_start     <= unit_start and own_e;
    x_take      <= go and own_e;
    x_f3        <= f3;
    x_a         <= x_e;
    x_b         <= z_e;
    u_md : entity work.rv_muldiv
      port map (clk, rst, md_start, f3, x_e, z_e, go and not own_e,
                md_done, md_result);
    process (clk)
    begin
      if rising_edge(clk) then
        if unit_start = '1' then
          md_busy <= '1';
        elsif unit_done = '1' and go = '1' then
          md_busy <= '0';
        end if;
        if rst = '1' then
          md_busy <= '0';
        end if;
      end if;
    end process;
    -- ]muldiv
  else generate
    hold_e      <= '0';
    unit_result <= (others => '0');
  end generate;

  g_csr : if ZICSR generate
    -- [csr
    csr_src    <= 27x"0" & insn_e(19 downto 15) when f3(2) = '1' else x_e;
    csr_writes <= '1' when f3(1 downto 0) = "01"
                        or insn_e(19 downto 15) /= "00000" else '0';
    retire     <= live_e and not hold_e and not trap;
    csr_en     <= live_e and c_e.system and (or f3) and not c_e.illegal
                  and not take_irq and go;
    u_csr : entity work.rv_csr
      generic map (M_EXT)
      port map (clk, rst, insn_e(31 downto 20), f3, csr_src, csr_writes,
                csr_en, csr_rdata, csr_bad, trap_m and go, mret and go, pc_m,
                cause_m, tval_m, retire and go, irq, irq_req, irq_cause,
                vector, mepc);
    -- ]csr
  else generate
    csr_rdata <= (others => '0');
    csr_bad   <= '0';
    irq_req   <= '0';
    irq_cause <= "00000";
    vector    <= std_logic_vector(unsigned(pc_m) + 4);
    mepc      <= (others => '0');
  end generate;

  ------------------------------------------------- memory, write back
  -- [memory
  process (clk)
  begin
    if rising_edge(clk) then
      if go = '1' then
        jump_m   <= redirect;
        trap_m   <= trap;
        cause_m  <= cause;
        tval_m   <= tval;
        pc_m     <= pc_e;
        target_m <= target;
        valid_m <= live_e and not hold_e and not trap;
        we_m    <= c_e.rd_we and (or rd(insn_e));
        load_m  <= c_e.load;
        mem_m   <= d_valid;
        res_m   <= res_e;
        rd_m    <= rd(insn_e);
        f3_m    <= f3;

        we_w    <= valid_m and we_m;
        rd_w    <= rd_m;
        data_w  <= wb_m;
      end if;
      if rst = '1' then
        jump_m  <= '0';
        trap_m  <= '0';
        valid_m <= '0';
        mem_m   <= '0';
        we_w    <= '0';
      end if;
    end if;
  end process;
  wb_m <= load_data(f3_m, res_m(1 downto 0), d_rdata) when load_m = '1'
          else res_m;

  process (clk)
  begin
    if rising_edge(clk) then
      if we_w = '1' then
        regs(to_integer(unsigned(rd_w))) <= data_w;
      end if;
    end if;
  end process;
  -- ]memory

  -- what the test bench sees; synthesis removes it if nobody listens
  -- [report
  t_e <= (valid => live_e and not hold_e and not take_irq,
          pc => pc_e, insn => insn_e,
          rd => rd(insn_e) and (4 downto 0 => c_e.rd_we and not trap),
          data => res_e, strb => strb and (3 downto 0 => not trap),
          addr => sum_e, wdata => store_data(f3, z_e), trap => trap);
  -- ]report
  process (clk)
  begin
    if rising_edge(clk) then
      if go = '1' then
        t_m <= t_e;
        t_w <= t_m;
        if t_m.rd /= "00000" then
          t_w.data <= wb_m;
        end if;
      end if;
      if rst = '1' then
        t_m.valid <= '0';
        t_w.valid <= '0';
      end if;
    end if;
  end process;
  process (all)
  begin
    trace <= t_w;
    trace.valid <= t_w.valid and go;
  end process;
end architecture;
