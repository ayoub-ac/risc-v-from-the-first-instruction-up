library ieee;
use ieee.std_logic_1164.all;
use work.rv_pkg.all;

-- core_top with the unit for dot products.
entity corex_top is
  generic (
    AW      : positive := 12;
    M_EXT   : boolean  := true;
    ZICSR   : boolean  := true;
    PREDICT : boolean  := true
  );
  port (
    clk, rst  : in  std_logic;
    irq       : in  std_logic_vector(2 downto 0);
    port_we   : out std_logic;
    port_data : out word_t
  );
end entity;

architecture rtl of corex_top is
  signal ie, dv, den : std_logic;
  signal ia, id, da, dw, dr : word_t;
  signal ds : std_logic_vector(3 downto 0);
  signal irq_r : std_logic_vector(2 downto 0) := "000";
  signal t  : trace_t;
  signal xs, xt, xd : std_logic;
  signal xf : std_logic_vector(2 downto 0);
  signal xa, xb, xr : word_t;
begin
  u_core : entity work.rv_corex
    generic map (x"00000000", M_EXT, ZICSR, PREDICT)
    port map (clk, rst, ie, ia, id, '1', dv, da, ds, dw, dr, '1',
              xs, xf, xa, xb, xt, xd, xr, irq_r, t);
  u_dot : entity work.rv_dot
    port map (clk, rst, xs, xa, xb, xt, xd, xr);
  den <= dv and not da(31);
  u_mem : entity work.mem_sync generic map (AW)
    port map (clk, ie, ia, id, den, da, ds, dw, dr);
  process (clk)
  begin
    if rising_edge(clk) then
      irq_r   <= irq;
      port_we <= dv and da(31) and (or ds);
      if dv = '1' and da(31) = '1' then
        port_data <= dw;
      end if;
    end if;
  end process;
end architecture;
