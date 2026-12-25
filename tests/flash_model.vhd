-- flash_model.vhd - an SPI flash that knows the command 03 (read). It holds the words of a file from address BASE on,
-- everything else is FF as in an empty flash. It checks the times of the S25FL128S for this command: at most 50 MHz, CS high
-- for at least 50 ns, data 8 ns after the falling edge.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.rv_pkg.all;

entity flash_model is
  generic (HEX : string := ""; BASE : natural := 16#300000#; AW : positive := 16);         -- 2**AW bytes are modelled
  port (cs_n, sck, mosi : in std_logic; miso : out std_logic := 'Z'; reads, bytes : out natural := 0);
end entity;

architecture sim of flash_model is
  type bytes_t is array (0 to 2 ** AW - 1) of std_logic_vector(7 downto 0);
  impure function load return bytes_t is
    file f     : text;
    variable l : line;
    variable w : word_t;
    variable m : bytes_t := (others => x"FF");
    variable k : natural := 0;
  begin
    if HEX /= "" then
      file_open(f, HEX, read_mode);
      while not endfile(f) loop
        readline(f, l);
        hread(l, w);
        for b in 0 to 3 loop
          m(k + b) := w(8 * b + 7 downto 8 * b);
        end loop;
        k := k + 4;
      end loop;
    end if;
    return m;
  end function;
  signal mem : bytes_t := load;
begin
  process
    variable command : std_logic_vector(7 downto 0);
    variable address : unsigned(23 downto 0);
    variable last, up : time := 0 ns;
    variable b       : std_logic_vector(7 downto 0);
    impure function byte(a : unsigned) return std_logic_vector is
    begin
      if a >= BASE and a < BASE + 2 ** AW then
        return mem(to_integer(a) - BASE);
      end if;
      return x"FF";
    end function;
    procedure rise is
    begin
      wait until rising_edge(sck) or cs_n = '1';
      assert now - last >= 20 ns or cs_n = '1' report "SCK is faster than 50 MHz" severity failure;
      last := now;
    end procedure;
  begin
    miso <= 'Z' after 8 ns;
    if cs_n /= '0' then
      up := now;
      wait until cs_n = '0';
      assert now - up >= 50 ns or up = 0 ns report "CS was high for less than 50 ns" severity failure;
    end if;
    read : loop
      for k in 7 downto 0 loop
        rise;
        exit read when cs_n = '1';
        command(k) := mosi;
      end loop;
      assert command = x"03" report "unknown command " & to_hstring(command) severity failure;
      for k in 23 downto 0 loop
        rise;
        exit read when cs_n = '1';
        address(k) := mosi;
      end loop;
      reads <= reads + 1;
      loop
        b := byte(address);
        for k in 7 downto 0 loop
          wait until falling_edge(sck) or cs_n = '1';
          exit read when cs_n = '1';
          miso <= 'X', b(k) after 8 ns;
        end loop;
        bytes <= bytes + 1;
        address := address + 1;
      end loop;
    end loop;
  end process;
end architecture;
