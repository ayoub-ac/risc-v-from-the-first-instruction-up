library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- Reads words from an SPI flash: command 03, 24 bits of address, then
-- as many words as wanted. After a reset it makes some clocks with
-- CS high, because STARTUPE2 swallows the first three (UG470).
entity flash_read is
  generic (T_HALF : positive := 2;             -- cycles SCK is low, high
           T_CSD  : positive := 5);            -- cycles CS is high
  port (
    clk, rst : in  std_logic;
    start    : in  std_logic;                  -- taken when idle = 1
    addr     : in  std_logic_vector(23 downto 0);
    words    : in  natural range 1 to 255;
    idle     : out std_logic;
    data     : out word_t;                     -- one word ...
    valid    : out std_logic := '0';           -- ... for one cycle
    cs_n     : out std_logic := '1';
    sck      : out std_logic := '0';
    mosi     : out std_logic;
    miso     : in  std_logic
  );
end entity;

architecture rtl of flash_read is
  type state_t is (WAKE, PAUSE, WAITING, COMMAND, READING);
  signal state : state_t := WAKE;
  signal high  : std_logic := '0';             -- the second half of SCK
  signal t     : natural range 0 to 15 := 0;
  signal n     : natural range 0 to 31 := 7;
  signal left  : natural range 0 to 255 := 0;
  signal sr    : word_t := (others => '0');
begin
  idle <= '1' when state = WAITING else '0';
  sck  <= high;
  mosi <= sr(31);
  data <= sr(7 downto 0) & sr(15 downto 8)     -- lowest byte first
          & sr(23 downto 16) & sr(31 downto 24);

  -- [read
  process (clk)
  begin
    if rising_edge(clk) then
      valid <= '0';
      t     <= t + 1;
      case state is
        when WAITING =>
          sr   <= x"03" & addr;
          left <= words;
          n    <= 31;
          t    <= 0;
          if start = '1' then
            cs_n  <= '0';
            state <= COMMAND;
          end if;
        when PAUSE =>
          if t = T_CSD - 1 then
            state <= WAITING;
          end if;
        when others =>                         -- SCK is running
          if t = T_HALF - 1 then
            t    <= 0;
            high <= not high;
          end if;
          if t = T_HALF - 1 and high = '1' then    -- a bit is complete
            sr <= sr(30 downto 0) & miso;
            n  <= 31 when n = 0 else n - 1;
            if n = 0 and state = WAKE then
              state <= PAUSE;
            elsif n = 0 and state = COMMAND then
              state <= READING;
            elsif n = 0 then
              valid <= '1';
              left  <= left - 1;
              if left = 1 then
                cs_n  <= '1';
                state <= PAUSE;
              end if;
            end if;
          end if;
      end case;
      if rst = '1' then
        cs_n  <= '1';
        high  <= '0';
        t     <= 0;
        n     <= 7;
        state <= WAKE;
      end if;
    end if;
  end process;
  -- ]read
end architecture;
