library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- UART with two FIFOs.
-- 0 send:    write a byte
-- 4 receive: bit 31 = nothing there, bits 7 to 0 the oldest byte;
--            a write takes it away
-- 8 status:  0 room to send, 1 all sent, 2 a byte is there,
--            3 a byte was lost, 4 a stop bit was wrong; a write clears 3, 4
-- C enable:  0 interrupt while a byte is there, 1 while there is room
entity rv_uart is
  generic (
    CLK_HZ : positive := 100_000_000;
    BAUD   : positive := 1_000_000;
    AW     : positive := 4                     -- 2**AW bytes in each FIFO
  );
  port (
    clk, rst : in  std_logic;
    write    : in  std_logic;
    addr     : in  std_logic_vector(3 downto 0);
    wdata    : in  word_t;
    rdata    : out word_t;
    irq      : out std_logic := '0';
    rxd      : in  std_logic;
    txd      : out std_logic
  );
end entity;

architecture rtl of rv_uart is
  subtype byte_t is std_logic_vector(7 downto 0);
  signal send, room, take, there      : std_logic;
  signal tx_byte, rx_byte, oldest     : byte_t;
  signal tx_valid, tx_ready           : std_logic;
  signal rx_valid, rx_error, rx_room  : std_logic;
  signal idle                         : std_logic;
  signal waiting                      : unsigned(AW downto 0);
  signal lost, broken                 : std_logic := '0';
  signal en                           : std_logic_vector(1 downto 0) := "00";
begin
  -- [parts
  send <= write when addr(3 downto 2) = "00" else '0';
  take <= write when addr(3 downto 2) = "01" else '0';

  u_out : entity work.fifo generic map (AW, 8)
    port map (clk, rst, send, wdata(7 downto 0), room,
              tx_valid, tx_byte, tx_ready, waiting);
  u_tx : entity work.uart_tx generic map (CLK_HZ, BAUD)
    port map (clk, tx_byte, tx_valid, tx_ready, txd);
  idle <= tx_ready when waiting = 0 else '0';

  u_rx : entity work.uart_rx generic map (CLK_HZ, BAUD)
    port map (clk, rxd, rx_byte, rx_valid, rx_error);
  u_in : entity work.fifo generic map (AW, 8)
    port map (clk, rst, rx_valid, rx_byte, rx_room,
              there, oldest, take, open);
  -- ]parts

  -- [registers
  process (clk)
  begin
    if rising_edge(clk) then
      irq <= (en(0) and there) or (en(1) and room);
      if write = '1' and addr(3 downto 2) = "10" then
        lost   <= '0';
        broken <= '0';
      elsif write = '1' and addr(3 downto 2) = "11" then
        en <= wdata(1 downto 0);
      end if;
      if rx_valid = '1' and rx_room = '0' then
        lost <= '1';
      end if;
      if rx_error = '1' then
        broken <= '1';
      end if;
      if rst = '1' then
        en     <= "00";
        lost   <= '0';
        broken <= '0';
      end if;
    end if;
  end process;

  with addr(3 downto 2) select rdata <=
    not there & 23x"0" & oldest                      when "01",
    27x"0" & broken & lost & there & idle & room     when "10",
    30x"0" & en                                      when "11",
    x"00000000"                                      when others;
  -- ]registers
end architecture;
