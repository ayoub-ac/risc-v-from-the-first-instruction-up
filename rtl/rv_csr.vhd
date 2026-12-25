library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- Machine mode: status, traps, interrupts and counters.
entity rv_csr is
  generic (M_EXT : boolean := true);
  port (
    clk, rst  : in  std_logic;
    addr      : in  std_logic_vector(11 downto 0);
    f3        : in  std_logic_vector(2 downto 0);
    src       : in  word_t;                    -- rs1 or the 5-bit constant
    writes    : in  std_logic;                 -- the instruction may write
    en        : in  std_logic;                 -- ... and it finishes now
    rdata     : out word_t;
    bad       : out std_logic;                 -- no such register
    trap      : in  std_logic;
    mret      : in  std_logic;
    epc       : in  word_t;
    cause     : in  std_logic_vector(4 downto 0);  -- bit 4: interrupt
    tval      : in  word_t;
    retire    : in  std_logic;
    irq       : in  std_logic_vector(2 downto 0);  -- external, timer, software
    irq_take  : out std_logic;
    irq_cause : out std_logic_vector(4 downto 0);
    vector    : out word_t;
    mepc      : out word_t
  );
end entity;

architecture rtl of rv_csr is
  -- [regs
  signal mie_bit, mpie             : std_logic := '0';    -- mstatus
  signal en_ext, en_tim, en_soft   : std_logic := '0';    -- mie
  signal tvec, epc_r, scratch      : word_t := (others => '0');
  signal cause_r, tval_r           : word_t := (others => '0');
  signal cycle, instret            : unsigned(63 downto 0) := (others => '0');
  -- ]regs
  signal old, new_v : word_t;
  signal we         : std_logic;
begin
  -- [read
  process (all)
  begin
    old <= (others => '0');
    bad <= '0';
    case addr is
      when x"300" => old(3) <= mie_bit;  old(7) <= mpie;
                     old(12 downto 11) <= "11";
      when x"301" => old <= x"40000100";
                     old(12) <= '1' when M_EXT else '0';
      when x"304" => old(11) <= en_ext;  old(7) <= en_tim;
                     old(3)  <= en_soft;
      when x"344" => old(11) <= irq(2);  old(7) <= irq(1);
                     old(3)  <= irq(0);
      when x"305" => old <= tvec;
      when x"340" => old <= scratch;
      when x"341" => old <= epc_r;
      when x"342" => old <= cause_r;
      when x"343" => old <= tval_r;
      when x"B00" | x"C00" => old <= std_logic_vector(cycle(31 downto 0));
      when x"B80" | x"C80" => old <= std_logic_vector(cycle(63 downto 32));
      when x"B02" | x"C02" => old <= std_logic_vector(instret(31 downto 0));
      when x"B82" | x"C82" => old <= std_logic_vector(instret(63 downto 32));
      when x"F11" | x"F12" | x"F13" | x"F14" => null;
      when others => bad <= '1';
    end case;
    if addr(11 downto 10) = "11" and writes = '1' then
      bad <= '1';                              -- a read-only register
    end if;
  end process;
  rdata <= old;
  -- ]read

  -- [write
  with f3(1 downto 0) select new_v <=
    src             when "01",
    old or src      when "10",
    old and not src when others;
  we <= en and writes and not bad;

  process (clk)
  begin
    if rising_edge(clk) then
      cycle <= cycle + 1;
      if retire = '1' and not (we = '1' and addr(6 downto 0) = 7x"02") then
        instret <= instret + 1;                -- a write is not counted
      end if;
      if we = '1' then
        case addr is
          when x"300" => mie_bit <= new_v(3);  mpie <= new_v(7);
          when x"304" => en_ext  <= new_v(11); en_tim <= new_v(7);
                         en_soft <= new_v(3);
          when x"305" => tvec    <= new_v(31 downto 2) & "00";
          when x"340" => scratch <= new_v;
          when x"341" => epc_r   <= new_v(31 downto 2) & "00";
          when x"342" => cause_r <= new_v;
          when x"343" => tval_r  <= new_v;
          when x"B00" => cycle(31 downto 0)    <= unsigned(new_v);
          when x"B80" => cycle(63 downto 32)   <= unsigned(new_v);
          when x"B02" => instret(31 downto 0)  <= unsigned(new_v);
          when x"B82" => instret(63 downto 32) <= unsigned(new_v);
          when others => null;
        end case;
      end if;
      -- ]write
      -- [trap
      if trap = '1' then
        epc_r   <= epc;
        cause_r <= cause(4) & (30 downto 4 => '0') & cause(3 downto 0);
        tval_r  <= tval;
        mpie    <= mie_bit;
        mie_bit <= '0';
      elsif mret = '1' then
        mie_bit <= mpie;
        mpie    <= '1';
      end if;
      -- ]trap
      if rst = '1' then
        mie_bit <= '0';
        mpie    <= '0';
        en_ext  <= '0';
        en_tim  <= '0';
        en_soft <= '0';
      end if;
    end if;
  end process;

  -- [irq
  irq_take <= mie_bit and ((irq(2) and en_ext) or (irq(1) and en_tim)
                           or (irq(0) and en_soft));
  irq_cause <= "11011" when (irq(2) and en_ext) = '1' else
               "10011" when (irq(0) and en_soft) = '1' else
               "10111";
  -- ]irq
  vector <= tvec;
  mepc   <= epc_r;
end architecture;
