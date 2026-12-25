-- tb_rv.vhd - runs a program on one of the cores and writes down every finished instruction.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;
use std.textio.all;
use work.rv_pkg.all;

entity tb_rv is
  generic (
    CORE   : string  := "single";
    HEX    : string  := "prog.hex";
    TRACE  : string  := "";
    CYCLES : natural := 200_000;
    WAITS  : natural := 0;          -- longest random wait of the memories
    IRQS   : natural := 0           -- interrupts at random times: the seed
  );
end entity;

architecture sim of tb_rv is
  constant WORDS : natural := 32768;                 -- 128 KB
  type mem_t is array (0 to WORDS - 1) of word_t;

  impure function load return mem_t is
    file f : text open read_mode is HEX;
    variable l : line;
    variable m : mem_t := (others => (others => '0'));
    variable i : natural := 0;
  begin
    while not endfile(f) loop
      readline(f, l);
      hread(l, m(i));
      i := i + 1;
    end loop;
    return m;
  end function;

  function at(a : word_t) return natural is
  begin
    if is_x(a) then return 0; end if;
    return to_integer(unsigned(a(16 downto 2)));
  end function;

  signal clk : std_logic := '0';
  signal rst : std_logic := '1';
  signal ia, id, da, dw, dr : word_t := (others => '0');
  signal ds   : std_logic_vector(3 downto 0);
  signal irq  : std_logic_vector(2 downto 0) := "000";
  signal ie, dv : std_logic := '1';
  signal ir, dk : std_logic := '1';
  signal t    : trace_t;
  signal done : boolean := false;
begin
  clk <= not clk after 5 ns when not done else '0';
  rst <= '0' after 22 ns;

  g_single : if CORE = "single" generate
    dut : entity work.rv_single
      port map (clk, rst, ia, id, da, dw, ds, dr, t);
  elsif CORE = "pipe" generate
    dut : entity work.rv_core
      generic map (M_EXT => false, ZICSR => false, PREDICT => false)
      port map (clk, rst, ie, ia, id, ir, dv, da, ds, dw, dr, dk, irq, t);
  elsif CORE = "pipem" generate
    dut : entity work.rv_core
      generic map (M_EXT => true, ZICSR => false, PREDICT => false)
      port map (clk, rst, ie, ia, id, ir, dv, da, ds, dw, dr, dk, irq, t);
  elsif CORE = "corex" or CORE = "corexw" generate                      -- with an instruction of its own
    signal xs, xt, xd : std_logic;
    signal xf : std_logic_vector(2 downto 0);
    signal xa, xb, xr : word_t;
  begin
    dut : entity work.rv_corex
      port map (clk, rst, ie, ia, id, ir, dv, da, ds, dw, dr, dk, xs, xf, xa, xb, xt, xd, xr, irq, t);
    u_dot : entity work.rv_dot
      port map (clk, rst, xs, xa, xb, xt, xd, xr);
  elsif CORE(1 to 3) = "axi" generate                -- data through AXI4-Lite
    signal cv, ck, awv, awr, wv, wr, bv, br, arv, arr, rv, rr : std_logic;
    signal ca, cw, cr, awa, wd, ara, rd : word_t;
    signal cs, ws : std_logic_vector(3 downto 0);
    signal b2, r2 : std_logic_vector(1 downto 0);
  begin
    dut : entity work.rv_core
      port map (clk, rst, ie, ia, id, ir, cv, ca, cs, cw, cr, ck, irq, t);
    u_bridge : entity work.rv_axil
      port map (clk, rst, cv, ca, cs, cw, cr, ck, open,
                awa, awv, awr, wd, ws, wv, wr, b2, bv, br,
                ara, arv, arr, rd, r2, rv, rr);
    u_slave : entity work.axi_slave
      generic map (WAITS)
      port map (clk, rst, awa, awv, awr, wd, ws, wv, wr, b2, bv, br,
                ara, arv, arr, rd, r2, rv, rr, dv, da, ds, dw, dr);
  else generate
    dut : entity work.rv_core
      port map (clk, rst, ie, ia, id, ir, dv, da, ds, dw, dr, dk, irq, t);
  end generate;

  process (clk, ia, da)
    variable mem      : mem_t := load;
    variable n, count : natural := 0;
    variable wi, wd   : natural := 0;                -- cycles left to wait
    variable ni, nd   : word_t;                      -- the words
    variable s1, s2   : positive := 42;
    variable l        : line;
    file f            : text;
    variable open_f   : boolean := false;

    type times_t is array (0 to 2) of natural;
    variable at_n     : times_t := (60, 90, 120);    -- a line goes up

    impure function random(n : natural) return natural is
      variable r : real;
    begin
      uniform(s1, s2, r);
      return natural(floor(r * real(n + 1)));
    end function;
    impure function wait_time return natural is
    begin
      if WAITS = 0 or CORE(1 to 3) = "axi" then return 0; end if;
      return random(WAITS);
    end function;
  begin
    if TRACE /= "" and not open_f then
      file_open(f, TRACE, write_mode);
      open_f := true;
    end if;
    if rising_edge(clk) then
      if n = 0 then s1 := s1 + IRQS; end if;
      n := n + 1;
      -- interrupts at random times, until the program answers
      if IRQS > 0 then
        for k in 0 to 2 loop
          if irq(k) = '0' and n = at_n(k) then
            irq(k) <= '1';
            write(l, "up " & to_string(4 * k + 3) & " " & to_string(n));
            writeline(f, l);
          end if;
        end loop;
      end if;
      -- memories with a register, and a random wait if WAITS > 0
      if CORE /= "single" then
        -- [waits
        if ir = '1' and ie = '1' then                  -- a new request
          ni := mem(at(ia));
          wi := wait_time;
        elsif wi > 0 then
          wi := wi - 1;
        end if;
        ir <= '1' when wi = 0 else '0';
        id <= ni  when wi = 0 else x"FFFFFFFF";        -- not yet
        -- ]waits
        if dk = '1' and dv = '1' then
          nd := mem(at(da));
          wd := wait_time;
        elsif wd > 0 then
          wd := wd - 1;
        end if;
        dr <= nd when wd = 0 else x"FFFFFFFF";
      end if;
      if rst = '0' and ds /= "0000" and (dv and dk) = '1' then
        if IRQS > 0 then                             -- each store only once?
          write(l, "bus m" & to_hstring(da) & "=" & to_hstring(dw) & "/"
                   & to_string(ds));
          writeline(f, l);
        end if;
        if da(31 downto 28) = x"4" then              -- the outside world
          if da(3 downto 0) = x"0" then
            write(l, string'("exit ") & to_hstring(dw) & " after "
                     & to_string(count) & " instructions, "
                     & to_string(n - 2) & " cycles");
            writeline(output, l);
            done <= true after 100 ns;
          elsif da(3 downto 0) = x"8" then           -- a line goes down
            irq(to_integer(unsigned(dw(3 downto 2)))) <= '0';
            at_n(to_integer(unsigned(dw(3 downto 2)))) := n + 8 + random(600);
          elsif not done then
            write(std.textio.output, "" & character'val(to_integer(
                  unsigned(dw(7 downto 0)))));
          end if;
        else
          for k in 0 to 3 loop
            if ds(k) then
              mem(at(da))(8 * k + 7 downto 8 * k) := dw(8 * k + 7 downto 8 * k);
            end if;
          end loop;
        end if;
      end if;
      if CORE /= "single" then
        dk <= '1' when wd = 0 else '0';
      end if;
      if rst = '0' and t.valid = '1' then
        count := count + 1;
        if open_f then
          write(l, to_hstring(t.pc) & " " & to_hstring(t.insn));
          if t.rd /= "00000" then
            write(l, " x" & to_string(to_integer(unsigned(t.rd)))
                     & "=" & to_hstring(t.data));
          end if;
          if t.strb /= "0000" then
            write(l, " m" & to_hstring(t.addr) & "=" & to_hstring(t.wdata)
                     & "/" & to_string(t.strb));
          end if;
          if t.trap then write(l, string'(" trap")); end if;
          if IRQS > 0 then write(l, " @" & to_string(n)); end if;
          writeline(f, l);
        end if;
      end if;
      if n > CYCLES then
        write(l, string'("no end after ") & to_string(CYCLES) & " cycles");
        writeline(output, l);
        done <= true;
      end if;
    end if;
    if CORE = "single" then
      id <= mem(at(ia));
      dr <= mem(at(da));
    end if;
  end process;
end architecture;
