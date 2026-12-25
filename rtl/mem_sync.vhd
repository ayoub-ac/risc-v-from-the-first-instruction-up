library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.rv_pkg.all;

-- Block RAM with two ports: instructions at the left, data at the right.
entity mem_sync is
  generic (
    AW  : positive := 12;                            -- 2**AW words
    HEX : string   := ""                             -- contents
  );
  port (
    clk     : in  std_logic;
    i_en    : in  std_logic;
    i_addr  : in  word_t;
    i_rdata : out word_t;
    d_en    : in  std_logic;
    d_addr  : in  word_t;
    d_strb  : in  std_logic_vector(3 downto 0);
    d_wdata : in  word_t;
    d_rdata : out word_t
  );
end entity;

architecture rtl of mem_sync is
  type ram_t is array (0 to 2 ** AW - 1) of word_t;
  -- [load
  impure function load return ram_t is
    file f     : text;
    variable l : line;
    variable m : ram_t := (others => (others => '0'));
    variable k : natural := 0;
  begin
    if HEX /= "" then
      file_open(f, HEX, read_mode);
      while not endfile(f) loop
        readline(f, l);
        hread(l, m(k));
        k := k + 1;
      end loop;
    end if;
    return m;
  end function;
  signal ram : ram_t := load;
  -- ]load
begin
  -- [body
  process (clk)
    variable i, d : natural range 0 to 2 ** AW - 1;
  begin
    if rising_edge(clk) then
      i := to_integer(unsigned(i_addr(AW + 1 downto 2)));
      d := to_integer(unsigned(d_addr(AW + 1 downto 2)));
      if i_en = '1' then
        i_rdata <= ram(i);
      end if;
      if d_en = '1' then
        d_rdata <= ram(d);
        for k in 0 to 3 loop
          if d_strb(k) = '1' then
            ram(d)(8 * k + 7 downto 8 * k)
              <= d_wdata(8 * k + 7 downto 8 * k);
          end if;
        end loop;
      end if;
    end if;
  end process;
  -- ]body
end architecture;
