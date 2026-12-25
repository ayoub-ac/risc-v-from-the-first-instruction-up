library ieee;
use ieee.std_logic_1164.all;

-- The system on the board Arty A7-35.
entity arty_top is
  generic (HEX    : string   := "";
           AW     : positive := 14;
           CLK_HZ : positive := 100_000_000;
           BAUD   : positive := 1_000_000);
  port (clk    : in  std_logic;
        ck_rst : in  std_logic;                        -- button, 0 = pressed
        sw     : in  std_logic_vector(3 downto 0);
        btn    : in  std_logic_vector(3 downto 0);
        led    : out std_logic_vector(3 downto 0);
        rxd    : in  std_logic;
        txd    : out std_logic);
end entity;

architecture rtl of arty_top is
  signal pins_out : std_logic_vector(7 downto 0);
  -- [reset
  signal pressed : std_logic;
  signal hold    : std_logic_vector(15 downto 0) := (others => '1');
begin
  u_rst : entity work.sync_bit port map (clk, not ck_rst, pressed);
  process (clk)
  begin
    if rising_edge(clk) then                           -- 16 cycles more
      hold <= hold(14 downto 0) & '0' when pressed = '0'
              else (others => '1');
    end if;
  end process;
  -- ]reset

  u_soc : entity work.soc_top
    generic map (AW => AW, HEX => HEX, CLK_HZ => CLK_HZ, BAUD => BAUD)
    port map (clk => clk, rst => hold(15), pins_in => btn & sw,
              pins_out => pins_out, rxd => rxd, txd => txd,
              event => '0');
  led <= pins_out(3 downto 0);
end architecture;
