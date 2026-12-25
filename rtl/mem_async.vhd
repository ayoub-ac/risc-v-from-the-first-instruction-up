library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- Memory in LUTs: it answers in the same cycle.
entity mem_async is
  generic (AW : positive := 10);                     -- 2**AW words
  port (
    clk   : in  std_logic;
    addr  : in  word_t;
    strb  : in  std_logic_vector(3 downto 0);
    wdata : in  word_t;
    rdata : out word_t
  );
end entity;

architecture rtl of mem_async is
  type ram_t is array (0 to 2 ** AW - 1) of word_t;
  signal ram : ram_t := (others => (others => '0'));
  signal a   : natural range 0 to 2 ** AW - 1;
begin
  -- [body
  a     <= to_integer(unsigned(addr(AW + 1 downto 2)));
  rdata <= ram(a);
  process (clk)
  begin
    if rising_edge(clk) then
      for k in 0 to 3 loop
        if strb(k) = '1' then
          ram(a)(8 * k + 7 downto 8 * k) <= wdata(8 * k + 7 downto 8 * k);
        end if;
      end loop;
    end if;
  end process;
  -- ]body
end architecture;
