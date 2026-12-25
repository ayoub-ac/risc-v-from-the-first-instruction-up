library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- Four products of signed bytes and their sum, in three cycles.
entity rv_dot is
  port (
    clk, rst : in  std_logic;
    start    : in  std_logic;                  -- a and b are valid
    a, b     : in  word_t;
    take     : in  std_logic;                  -- the result is accepted
    done     : out std_logic := '0';
    result   : out word_t
  );
end entity;

architecture rtl of rv_dot is
  -- [body
  type bytes_t    is array (0 to 3) of signed(7 downto 0);
  type products_t is array (0 to 3) of signed(15 downto 0);
  signal x, y : bytes_t    := (others => (others => '0'));
  signal p    : products_t := (others => (others => '0'));
  signal busy : std_logic  := '0';
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if start = '1' then                      -- cycle 1: copy them
        for k in 0 to 3 loop
          x(k) <= signed(a(8 * k + 7 downto 8 * k));
          y(k) <= signed(b(8 * k + 7 downto 8 * k));
        end loop;
      end if;
      if busy = '1' then                       -- cycle 2: multiply
        for k in 0 to 3 loop
          p(k) <= x(k) * y(k);
        end loop;
      end if;
      busy <= start;
      done <= busy or (done and not take);
      if rst = '1' then
        busy <= '0';
        done <= '0';
      end if;
    end if;
  end process;
  -- cycle 3: add
  result <= std_logic_vector(resize(
    (resize(p(0), 18) + p(1)) + (resize(p(2), 18) + p(3)), 32));
  -- ]body
end architecture;
