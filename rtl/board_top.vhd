library ieee;
use ieee.std_logic_1164.all;
use work.rv_pkg.all;
library unisim;
use unisim.vcomponents.all;

-- The complete system of the book on the board Arty A7-35: processor
-- with dot4, 64 KB of RAM, flash with cache, UART, timer, GPIO, AXI.
entity board_top is
  generic (HEX    : string   := "";                    -- the boot loader
           CLK_HZ : positive := 100_000_000;
           BAUD   : positive := 1_000_000);
  port (clk    : in  std_logic;
        ck_rst : in  std_logic;                        -- button, 0 = pressed
        sw     : in  std_logic_vector(3 downto 0);
        btn    : in  std_logic_vector(3 downto 0);
        led    : out std_logic_vector(3 downto 0);
        rxd    : in  std_logic;
        txd    : out std_logic;
        qspi_cs_n                    : out std_logic;
        qspi_mosi, qspi_wp_n, qspi_hold_n : out std_logic;
        qspi_miso                    : in  std_logic);
end entity;

architecture rtl of board_top is
  signal pins_out : std_logic_vector(7 downto 0);
  signal pressed, sck : std_logic;
  signal hold     : std_logic_vector(15 downto 0) := (others => '1');
begin
  u_rst : entity work.sync_bit port map (clk, not ck_rst, pressed);
  process (clk)
  begin
    if rising_edge(clk) then
      hold <= hold(14 downto 0) & '0' when pressed = '0'
              else (others => '1');
    end if;
  end process;

  u_soc : entity work.socf_top
    generic map (OWN => true, HEX => HEX, CLK_HZ => CLK_HZ, BAUD => BAUD)
    port map (clk => clk, rst => hold(15), pins_in => btn & sw,
              pins_out => pins_out, rxd => rxd, txd => txd,
              event => '0', cs_n => qspi_cs_n, sck => sck,
              mosi => qspi_mosi, miso => qspi_miso);
  led <= pins_out(3 downto 0);

  -- [startup
  -- the clock pin of the flash belongs to the configuration logic
  u_cclk : STARTUPE2
    port map (CLK => '0', GSR => '0', GTS => '0', KEYCLEARB => '1',
              PACK => '0', USRDONEO => '1', USRDONETS => '1',
              USRCCLKO => sck, USRCCLKTS => '0',
              CFGCLK => open, CFGMCLK => open, EOS => open, PREQ => open);
  qspi_wp_n   <= '1';                          -- these two data wires are
  qspi_hold_n <= '1';                          -- not used: keep them high
  -- ]startup
end architecture;
