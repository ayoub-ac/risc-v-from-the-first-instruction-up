library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- The machine timer: 0 and 4 mtime, 8 and C mtimecmp.
entity rv_timer is
  port (
    clk, rst : in  std_logic;
    write    : in  std_logic;
    addr     : in  std_logic_vector(3 downto 0);
    wdata    : in  word_t;
    rdata    : out word_t;
    irq      : out std_logic := '0'
  );
end entity;

architecture rtl of rv_timer is
  -- [body
  signal mtime    : unsigned(63 downto 0) := (others => '0');
  signal mtimecmp : unsigned(63 downto 0) := (others => '1');
begin
  process (clk)
  begin
    if rising_edge(clk) then
      -- [count
      mtime <= mtime + 1;
      irq   <= mtime ?>= mtimecmp;
      if write = '1' then
        case addr(3 downto 2) is
          when "00"   => mtime(31 downto 0)     <= unsigned(wdata);
          when "01"   => mtime(63 downto 32)    <= unsigned(wdata);
          when "10"   => mtimecmp(31 downto 0)  <= unsigned(wdata);
          when others => mtimecmp(63 downto 32) <= unsigned(wdata);
        end case;
      end if;
      -- ]count
      if rst = '1' then
        mtime    <= (others => '0');
        mtimecmp <= (others => '1');           -- in 5,800 years
        irq      <= '0';
      end if;
    end if;
  end process;

  with addr(3 downto 2) select rdata <=
    std_logic_vector(mtime(31 downto 0))     when "00",
    std_logic_vector(mtime(63 downto 32))    when "01",
    std_logic_vector(mtimecmp(31 downto 0))  when "10",
    std_logic_vector(mtimecmp(63 downto 32)) when others;
  -- ]body
end architecture;
