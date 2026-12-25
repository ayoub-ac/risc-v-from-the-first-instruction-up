-- startupe2.vhd - what our design needs of the Xilinx primitive STARTUPE2: the clock for the flash goes through it. Like the real
-- one (UG470, DS181) it swallows the first three periods, and the clock arrives 7.5 ns later. The pin is the signal cclk of the package pins.
library ieee;
use ieee.std_logic_1164.all;
package pins is
  signal cclk : std_logic := '0';
end package;

library ieee;
use ieee.std_logic_1164.all;
package vcomponents is
  component STARTUPE2 is
    generic (PROG_USR : string := "FALSE"; SIM_CCLK_FREQ : real := 0.0);
    port (CFGCLK, CFGMCLK, EOS, PREQ : out std_ulogic;
          CLK, GSR, GTS, KEYCLEARB, PACK, USRCCLKO, USRCCLKTS, USRDONEO, USRDONETS : in std_ulogic);
  end component;
end package;

library ieee;
use ieee.std_logic_1164.all;
entity STARTUPE2 is
  generic (PROG_USR : string := "FALSE"; SIM_CCLK_FREQ : real := 0.0);
  port (CFGCLK, CFGMCLK, EOS, PREQ : out std_ulogic;
        CLK, GSR, GTS, KEYCLEARB, PACK, USRCCLKO, USRCCLKTS, USRDONEO, USRDONETS : in std_ulogic);
end entity;

architecture model of STARTUPE2 is
begin
  process
  begin
    for k in 1 to 3 loop
      wait until falling_edge(USRCCLKO);
    end loop;
    loop
      work.pins.cclk <= transport USRCCLKO after 7.5 ns;
      wait on USRCCLKO;
    end loop;
  end process;
end architecture;
