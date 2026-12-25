library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- A flash memory as program memory: instructions through a cache with
-- 2**LW lines of 2**WW words, data without a cache. A store changes
-- nothing in the flash; it empties the cache.
entity rv_flash is
  generic (LW : positive := 6; WW : positive := 3; T_HALF : positive := 2);
  port (
    clk, rst : in  std_logic;
    i_en     : in  std_logic;                  -- the bus of rv_core
    i_addr   : in  word_t;
    i_rdata  : out word_t;
    i_ready  : out std_logic;
    d_valid  : in  std_logic;                  -- counts if d_ready = 1
    d_addr   : in  word_t;
    d_store  : in  std_logic;
    d_rdata  : out word_t := (others => '0');
    d_ready  : out std_logic;
    cs_n, sck, mosi : out std_logic;
    miso     : in  std_logic
  );
end entity;

architecture rtl of rv_flash is
  -- [address
  -- 23 ... | LW bits: which line | WW bits: which word | 1 0
  constant LO : positive := WW + 2;            -- the lowest bit of the line
  constant HI : positive := LO + LW - 1;
  subtype tag_t is std_logic_vector(23 downto HI + 1);
  function line_of(a : std_logic_vector) return natural is
  begin
    return to_integer(unsigned(a(HI downto LO)));
  end function;
  -- ]address
  type tags_t  is array (0 to 2 ** LW - 1) of tag_t;
  type words_t is array (0 to 2 ** (LW + WW) - 1) of word_t;
  signal tags  : tags_t  := (others => (others => '0'));
  signal words : words_t := (others => (others => '0'));
  signal full  : std_logic_vector(0 to 2 ** LW - 1) := (others => '0');

  signal hit   : std_logic := '1';             -- also: nothing to do
  signal want  : std_logic_vector(23 downto 0) := (others => '0');
  signal again : std_logic := '0';             -- the line has arrived
  signal d_wait : std_logic := '0';
  signal d_want : std_logic_vector(23 downto 0) := (others => '0');

  signal start, idle, valid, filling : std_logic := '0';
  signal addr : std_logic_vector(23 downto 0);
  signal data : word_t;
  signal size : natural range 1 to 255;
  signal k    : unsigned(WW - 1 downto 0) := (others => '0');
  signal ra   : std_logic_vector(23 downto 0);
begin
  i_ready <= hit;
  d_ready <= not d_wait;

  -- [ask
  ra <= want when again = '1' else i_addr(23 downto 0);
  process (clk)
    variable l : natural range 0 to 2 ** LW - 1;
  begin
    if rising_edge(clk) then
      l := line_of(ra);
      if i_en = '1' or again = '1' then
        i_rdata <= words(to_integer(unsigned(ra(HI downto 2))));
      end if;
      if i_en = '1' then
        want <= i_addr(23 downto 0);
        hit  <= full(l) and (tags(l) ?= i_addr(tag_t'range));
      elsif again = '1' then
        hit <= '1';
      end if;
      if rst = '1' then
        hit <= '1';
      end if;
    end if;
  end process;
  -- ]ask

  -- [who
  -- a load comes first: the complete pipeline waits for it
  start <= d_wait or not (hit or again);
  addr  <= d_want when d_wait = '1' else
           want(23 downto LO) & (LO - 1 downto 0 => '0');
  size  <= 1 when d_wait = '1' else 2 ** WW;
  -- ]who

  -- [fill
  process (clk)
    variable l : natural range 0 to 2 ** LW - 1;
  begin
    if rising_edge(clk) then
      l := line_of(want);
      again <= '0';
      if idle = '1' and start = '1' then
        filling <= not d_wait;
        k       <= (others => '0');
        if d_wait = '0' then
          full(l) <= '0';                      -- half a line is no line
          tags(l) <= want(tag_t'range);
        end if;
      end if;
      if valid = '1' and filling = '1' then
        words(to_integer(unsigned(want(HI downto LO)) & k)) <= data;
        k <= k + 1;
        if k = 2 ** WW - 1 then
          full(l) <= '1';
          again   <= '1';
        end if;
      end if;
      if valid = '1' and filling = '0' then
        d_rdata <= data;
        d_wait  <= '0';
      end if;
      if d_valid = '1' and d_wait = '0' then
        d_want <= d_addr(23 downto 2) & "00";
        d_wait <= not d_store;
      end if;
      if rst = '1' or (d_valid and d_store and not d_wait) = '1' then
        full <= (others => '0');
      end if;
      if rst = '1' then
        d_wait <= '0';
      end if;
    end if;
  end process;
  -- ]fill

  u_read : entity work.flash_read generic map (T_HALF => T_HALF)
    port map (clk, rst, start, addr, size, idle, data, valid,
              cs_n, sck, mosi, miso);
end architecture;
