library ieee;
use ieee.std_logic_1164.all;
use work.rv_pkg.all;

-- The single-cycle core with its two memories, for the timing report.
entity single_top is
  generic (AW : positive := 10);
  port (
    clk, rst   : in  std_logic;
    load       : in  std_logic;                      -- writes the program
    load_addr  : in  word_t;
    load_data  : in  word_t;
    port_we    : out std_logic;
    port_data  : out word_t
  );
end entity;

architecture rtl of single_top is
  signal ia, ia_m, id, da, dw, dr : word_t;
  signal ds, dsm : std_logic_vector(3 downto 0);
  signal t : trace_t;
begin
  ia_m <= load_addr when load = '1' else ia;
  u_imem : entity work.mem_async generic map (AW)
    port map (clk, ia_m, (3 downto 0 => load), load_data, id);
  dsm <= ds and (3 downto 0 => not da(31));
  u_dmem : entity work.mem_async generic map (AW)
    port map (clk, da, dsm, dw, dr);
  u_core : entity work.rv_single
    port map (clk, rst, ia, id, da, dw, ds, dr, t);
  process (clk)
  begin
    if rising_edge(clk) then
      port_we <= (or ds) and da(31);
      if (or ds) = '1' and da(31) = '1' then
        port_data <= dw;
      end if;
    end if;
  end process;
end architecture;
