library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- Stands in for rv_muldiv in the proof: the same ports and the same
-- agreement, but easy operations and a waiting time of 1 to 4 cycles.
entity rv_muldiv is
  port (
    clk, rst : in  std_logic;
    start    : in  std_logic;
    f3       : in  std_logic_vector(2 downto 0);
    a, b     : in  word_t;
    take     : in  std_logic;
    done     : out std_logic;
    result   : out word_t
  );
end entity;

architecture easy of rv_muldiv is
  signal n    : unsigned(1 downto 0) := "00";
  signal busy : std_logic := '0';
  signal r    : word_t := (others => '0');
begin
  -- [easy
  process (clk)
    variable plus, minus : word_t;
  begin
    if rising_edge(clk) then
      plus  := std_logic_vector(unsigned(a) + unsigned(b));
      minus := std_logic_vector(unsigned(a) - unsigned(b));
      if start = '1' then
        case f3 is                             -- numbers of riscv-formal
          when "000"  => r <= plus  xor x"5876063e";           -- mul
          when "001"  => r <= plus  xor x"f6583fb7";           -- mulh
          when "010"  => r <= minus xor x"ecfbe137";           -- mulhsu
          when "011"  => r <= plus  xor x"949ce5e8";           -- mulhu
          when "100"  => r <= minus xor x"7f8529ec";           -- div
          when "101"  => r <= minus xor x"10e8fd70";           -- divu
          when "110"  => r <= minus xor x"8da68fa5";           -- rem
          when others => r <= minus xor x"3138d0e1";           -- remu
        end case;
        n    <= unsigned(a(1 downto 0));       -- any number of cycles
        busy <= '1';
      elsif busy = '1' and n /= 0 then
        n <= n - 1;
      elsif busy = '1' and take = '1' then
        busy <= '0';
      end if;
      if rst = '1' then
        busy <= '0';
      end if;
    end if;
  end process;
  done   <= busy when n = 0 else '0';
  result <= r;
  -- ]easy
end architecture;
