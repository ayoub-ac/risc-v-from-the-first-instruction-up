library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- Multiplier in DSP slices and a divider with one bit per cycle.
entity rv_muldiv is
  port (
    clk, rst : in  std_logic;
    start    : in  std_logic;                       -- operands are valid
    f3       : in  std_logic_vector(2 downto 0);
    a, b     : in  word_t;
    take     : in  std_logic;                       -- result is accepted
    done     : out std_logic;
    result   : out word_t
  );
end entity;

architecture rtl of rv_muldiv is
  type state_t is (IDLE, MUL, DIV, FINISH);
  signal state : state_t := IDLE;
  signal n     : natural range 0 to 31 := 0;
  -- [mulregs
  signal ma, mb : signed(32 downto 0) := (others => '0');
  signal m1, m2 : signed(65 downto 0) := (others => '0');
  signal high   : std_logic := '0';
  -- ]mulregs
  signal is_rem, neg_q, neg_r, is_div : std_logic := '0';
  signal r         : unsigned(31 downto 0) := (others => '0');
  signal q, d      : unsigned(31 downto 0) := (others => '0');
begin
  -- [mul
  process (clk)
  begin
    if rising_edge(clk) then
      if start = '1' then      -- the 33rd bit is the sign, or 0
        ma <= signed((a(31) and (f3(1) nand f3(0))) & a);
        mb <= signed((b(31) and not f3(1)) & b);
      end if;
      m1 <= ma * mb;
      m2 <= m1;
    end if;
  end process;
  -- ]mul

  -- [div
  process (clk)
    variable part : unsigned(32 downto 0);
    variable diff : unsigned(32 downto 0);
  begin
    if rising_edge(clk) then
      case state is
        when IDLE =>
          if start = '1' then
            is_div <= f3(2);
            high   <= or f3(1 downto 0);
            is_rem <= f3(1);
            neg_q  <= not f3(0) and (a(31) xor b(31)) and (or b);
            neg_r  <= not f3(0) and a(31);
            q      <= unsigned(a);
            d      <= unsigned(b);
            if f3(0) = '0' and a(31) = '1' then
              q <= 0 - unsigned(a);
            end if;
            if f3(0) = '0' and b(31) = '1' then
              d <= 0 - unsigned(b);
            end if;
            r      <= (others => '0');
            n      <= 31 when f3(2) = '1' else 2;
            state  <= DIV when f3(2) = '1' else MUL;
          end if;
        when MUL =>
          n <= n - 1;
          if n = 1 then
            state <= FINISH;
            n     <= 0;
          end if;
        when DIV =>
          part := r & q(31);
          diff := part - ('0' & d);
          r    <= part(31 downto 0) when diff(32) = '1'
                  else diff(31 downto 0);
          q    <= q(30 downto 0) & not diff(32);
          if n = 0 then
            state <= FINISH;
          else
            n <= n - 1;
          end if;
        when FINISH =>
          if take = '1' then
            state <= IDLE;
          end if;
      end case;
      if rst = '1' then
        state <= IDLE;
      end if;
    end if;
  end process;
  -- ]div

  -- [result
  done <= '1' when state = FINISH else '0';
  process (all)
    variable u : unsigned(31 downto 0);
  begin
    u := r when is_rem = '1' else q;
    if (is_rem and neg_r) or (not is_rem and neg_q) then
      u := 0 - u;
    end if;
    if is_div = '1' then
      result <= std_logic_vector(u);
    elsif high = '1' then
      result <= std_logic_vector(m2(63 downto 32));
    else
      result <= std_logic_vector(m2(31 downto 0));
    end if;
  end process;
  -- ]result
end architecture;
