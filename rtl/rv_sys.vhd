library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- What the program may ask about the system:
-- 0 identification, 4 clock cycles per second,
-- 8 the address of the first access that failed; a write clears it
entity rv_sys is
  generic (CLK_HZ : positive := 100_000_000);
  port (
    clk, rst : in  std_logic;
    write    : in  std_logic;
    addr     : in  std_logic_vector(3 downto 0);
    rdata    : out word_t;
    failed   : in  std_logic;                  -- an access failed ...
    where_at : in  word_t                      -- ... at this address
  );
end entity;

architecture rtl of rv_sys is
  signal first : word_t := (others => '0');
begin
  -- [body
  process (clk)
  begin
    if rising_edge(clk) then
      if failed = '1' and first = x"00000000" then
        first <= where_at;
      elsif write = '1' and addr(3 downto 2) = "10" then
        first <= (others => '0');
      end if;
      if rst = '1' then
        first <= (others => '0');
      end if;
    end if;
  end process;

  with addr(3 downto 2) select rdata <=
    x"52563031"                                when "00",    -- "RV01"
    std_logic_vector(to_unsigned(CLK_HZ, 32))  when "01",
    first                                      when "10",
    x"00000000"                                when others;
  -- ]body
end architecture;
