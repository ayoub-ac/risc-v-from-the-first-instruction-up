library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- FIFO with 2**AW words in block RAM. The oldest word waits at rd_data.
entity fifo is
  generic (AW : positive := 10; DW : positive := 8);
  port (clk, rst : in  std_logic;
        wr_valid : in  std_logic;
        wr_data  : in  std_logic_vector(DW - 1 downto 0);
        wr_ready : out std_logic;
        rd_valid : out std_logic := '0';
        rd_data  : out std_logic_vector(DW - 1 downto 0) := (others => '0');
        rd_ready : in  std_logic;
        count    : out unsigned(AW downto 0));
end entity;

architecture rtl of fifo is
  -- [body
  subtype word_t is std_logic_vector(DW - 1 downto 0);
  type ram_t is array (0 to 2 ** AW - 1) of word_t;
  signal ram          : ram_t := (others => (others => '0'));
  signal wptr, rptr   : unsigned(AW downto 0) := (others => '0');
  signal rnext        : unsigned(AW downto 0);
begin
  count    <= wptr - rptr;
  wr_ready <= not count(AW);                 -- 2**AW words: full
  rnext    <= rptr + 1 when rd_valid = '1' and rd_ready = '1' else rptr;

  process (clk)
  begin
    if rising_edge(clk) then
      if wr_valid = '1' and wr_ready = '1' then
        ram(to_integer(wptr(AW - 1 downto 0))) <= wr_data;
        wptr <= wptr + 1;
      end if;
      rd_data  <= ram(to_integer(rnext(AW - 1 downto 0)));
      rptr     <= rnext;
      rd_valid <= '1' when rnext /= wptr else '0';
      if rst = '1' then
        wptr     <= (others => '0');
        rptr     <= (others => '0');
        rd_valid <= '0';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
