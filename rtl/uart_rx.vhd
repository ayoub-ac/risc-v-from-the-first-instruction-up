library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_rx is
  generic (CLK_HZ : positive := 100_000_000; BAUD : positive := 115_200);
  port (clk   : in  std_logic;
        rxd   : in  std_logic;
        data  : out std_logic_vector(7 downto 0) := (others => '0');
        valid : out std_logic := '0';
        error : out std_logic := '0');
end entity;

architecture rtl of uart_rx is
  -- [body
  constant DIV : positive := (CLK_HZ + BAUD / 2) / BAUD;
  type state_t is (IDLE, START, BITS, STOP);
  signal state : state_t := IDLE;
  signal rx    : std_logic;
  signal t     : natural range 0 to DIV - 1 := 0;
  signal n     : natural range 0 to 7 := 0;
begin
  u_sync : entity work.sync_bit port map (clk, rxd, rx);

  process (clk)
  begin
    if rising_edge(clk) then
      valid <= '0';
      error <= '0';
      t     <= 0 when t = DIV - 1 else t + 1;
      case state is
        when IDLE =>
          t <= 0;
          n <= 0;
          if rx = '0' then
            state <= START;
          end if;
        when START =>
          if t = DIV / 2 - 1 then          -- the middle of the start bit
            t     <= 0;
            state <= BITS when rx = '0' else IDLE;
          end if;
        when BITS =>
          if t = DIV - 1 then              -- the middle of each data bit
            data <= rx & data(7 downto 1);
            if n = 7 then
              state <= STOP;
            else
              n <= n + 1;
            end if;
          end if;
        when STOP =>
          if t = DIV - 1 then
            valid <= rx;
            error <= not rx;
            state <= IDLE;
          end if;
      end case;
    end if;
  end process;
  -- ]body
end architecture;
