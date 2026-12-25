-- tb_soc.vhd - runs a program on the complete system. It writes every finished instruction to a file, receives what the
-- UART sends, and sends the characters of another file.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.rv_pkg.all;
library unisim;

entity tb_soc is
  generic (
    AW     : positive := 14;
    HEX    : string   := "prog.hex";
    TRACE  : string   := "soc.trace";
    TEXT_I : string   := "";                 -- sent to the system, one line after each prompt
    RAW    : boolean  := false;              -- the lines are bytes in hexadecimal, without an end of line
    TEXT_O : string   := "soc.txt";          -- what the system has sent
    FLASH  : string   := "";                 -- a program in the flash: then it is rv_socf
    LW     : positive := 6;                  -- its cache: 2**LW lines of 2**WW words
    WW     : positive := 3;
    BOARD  : boolean  := false;              -- the complete chip on the board, with the delays of its pins
    CYCLES : natural  := 200_000;
    BAUD   : positive := 1_000_000
  );
end entity;

architecture sim of tb_soc is
  constant BIT_T : time := 1 sec / BAUD;
  signal clk : std_logic := '0';
  signal rst : std_logic := '1';
  signal rxd, txd : std_logic := '1';
  signal pins_i, pins_o : std_logic_vector(7 downto 0) := x"00";
  signal awaddr, wdata, araddr, rdata     : word_t;
  signal awvalid, awready, wvalid, wready : std_logic;
  signal bvalid, bready, arvalid, arready : std_logic;
  signal rvalid, rready                   : std_logic;
  signal wstrb        : std_logic_vector(3 downto 0);
  signal bresp, rresp : std_logic_vector(1 downto 0);
  signal t    : trace_t;
  signal done : boolean := false;
  signal reads, bytes : natural := 0;        -- of the flash
  signal prompts : natural := 0;             -- how often '>' was received
begin
  clk <= not clk after 5 ns when not done else '0';
  rst <= '0' after 22 ns;
  pins_i <= pins_o(3 downto 0) & "0101";     -- four outputs come back

  small : if FLASH = "" generate
    dut : entity work.rv_soc generic map (AW => AW, HEX => HEX, BAUD => BAUD)
      port map (clk, rst, pins_i, pins_o, rxd, txd, awaddr, awvalid, awready, wdata, wstrb, wvalid, wready, bresp, bvalid,
                bready, araddr, arvalid, arready, rdata, rresp, rvalid, rready, t);
  end generate;
  whole : if BOARD generate
    signal cs_n, mosi, miso, cs_b, mosi_b, miso_b, wp_n, hold_n : std_logic;
    signal led : std_logic_vector(3 downto 0);
  begin
    dut : entity work.board_top generic map (HEX => HEX, BAUD => BAUD)
      port map (clk, not rst, pins_i(3 downto 0), pins_i(7 downto 4), led, rxd, txd, cs_n, mosi, wp_n, hold_n, miso_b, t);
    pins_o <= "0000" & led;
    -- on the way: 3 ns through a pin, 0.5 ns on the board
    cs_b   <= transport cs_n after 3.5 ns;
    mosi_b <= transport mosi after 3.5 ns;
    miso_b <= transport miso after 3.5 ns;
    chip : entity work.flash_model generic map (HEX => FLASH)
      port map (cs_b, unisim.pins.cclk, mosi_b, miso, reads, bytes);
    awaddr <= (others => '0'); wdata <= (others => '0'); araddr <= (others => '0'); wstrb <= "0000";
    awvalid <= '0'; wvalid <= '0'; bready <= '0'; arvalid <= '0'; rready <= '0';
  end generate;
  large : if FLASH /= "" and not BOARD generate
    signal cs_n, sck, mosi, miso : std_logic;
  begin
    dut : entity work.rv_socf generic map (AW => AW, LW => LW, WW => WW, HEX => HEX, BAUD => BAUD)
      port map (clk, rst, pins_i, pins_o, rxd, txd, awaddr, awvalid, awready, wdata, wstrb, wvalid, wready, bresp, bvalid,
                bready, araddr, arvalid, arready, rdata, rresp, rvalid, rready, cs_n, sck, mosi, miso, t);
    chip : entity work.flash_model generic map (HEX => FLASH)
      port map (cs_n, sck, mosi, miso, reads, bytes);
  end generate;
  -- the registers of volume 1; they count the falling edges on the line of the UART
  regs : entity work.axi_regs
    port map (clk, rst, awaddr(3 downto 0), awvalid, awready, wdata, wstrb, wvalid, wready, bresp, bvalid, bready,
              araddr(3 downto 0), arvalid, arready, rdata, rresp, rvalid, rready, open, open, '0');

  process (clk)
    file f            : text;
    variable open_f   : boolean := false;
    variable l        : line;
    variable n, count : natural := 0;
  begin
    if not open_f then
      file_open(f, TRACE, write_mode);
      open_f := true;
    end if;
    if rising_edge(clk) then
      n := n + 1;
      if rst = '0' and t.valid = '1' and not done then
        count := count + 1;
        write(l, to_hstring(t.pc) & " " & to_hstring(t.insn));
        if t.rd /= "00000" then
          write(l, " x" & to_string(to_integer(unsigned(t.rd))) & "=" & to_hstring(t.data));
        end if;
        if t.strb /= "0000" then
          write(l, " m" & to_hstring(t.addr) & "=" & to_hstring(t.wdata) & "/" & to_string(t.strb));
        end if;
        if t.trap then write(l, string'(" trap")); end if;
        write(l, " @" & to_string(n));
        writeline(f, l);
        if t.strb = "1111" and t.addr = x"40000000" then
          write(l, string'("exit ") & to_hstring(t.wdata) & " after " & to_string(count) & " instructions, " & to_string(n - 4) & " cycles, flash " & to_string(reads) & " reads " & to_string(bytes) & " bytes");
          writeline(output, l);
          done <= true after 100 ns;
        end if;
      end if;
      if n > CYCLES and not done then
        write(l, string'("no end after ") & to_string(CYCLES) & " cycles");
        writeline(output, l);
        done <= true;
      end if;
    end if;
  end process;

  -- [receive
  process                                    -- a UART of its own
    type bytes is file of character;
    file f     : bytes open write_mode is TEXT_O;
    variable c : std_logic_vector(7 downto 0);
  begin
    wait until falling_edge(txd);
    wait for BIT_T / 2;
    assert txd = '0' report "no start bit" severity failure;
    for k in 0 to 7 loop
      wait for BIT_T;
      c(k) := txd;
    end loop;
    wait for BIT_T;
    assert txd = '1' report "no stop bit" severity failure;
    write(f, character'val(to_integer(unsigned(c))));
    if c = x"3E" then prompts <= prompts + 1; end if;
  end process;
  -- ]receive

  process                                    -- one line of TEXT_I for each prompt
    file f     : text;
    variable l : line;
    variable s : character;
    variable c : std_logic_vector(7 downto 0);
    variable n : natural := 0;
    procedure send(x : character) is
    begin
      c := std_logic_vector(to_unsigned(character'pos(x), 8));
      rxd <= '0';
      wait for BIT_T;
      for k in 0 to 7 loop
        rxd <= c(k);
        wait for BIT_T;
      end loop;
      rxd <= '1';
      wait for BIT_T;
    end procedure;
  begin
    if TEXT_I = "" then wait; end if;
    file_open(f, TEXT_I, read_mode);
    while not endfile(f) loop
      n := n + 1;
      readline(f, l);
      if prompts < n then wait until prompts >= n; end if;
      wait for 3 us;
      while l'length > 0 loop
        if RAW then
          hread(l, c);
          s := character'val(to_integer(unsigned(c)));
        else
          read(l, s);
        end if;
        send(s);
      end loop;
      if not RAW then send(LF); end if;
    end loop;
    wait;
  end process;
end architecture;
