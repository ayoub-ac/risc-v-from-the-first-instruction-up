library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.rv_pkg.all;

-- The ALU of rv_pkg again, with one adder and one shifter.
entity rv_alu is
  port (
    op   : in  alu_t;
    a, b : in  word_t;
    y    : out word_t
  );
end entity;

architecture rtl of rv_alu is
  function reversed(v : word_t) return word_t is
    variable r : word_t;
  begin
    for k in 0 to 31 loop
      r(k) := v(31 - k);
    end loop;
    return r;
  end function;

  signal sub, lt, fill : std_logic;
  signal sum         : unsigned(32 downto 0);
  signal left, right : word_t;
  signal wide, moved : signed(32 downto 0);
begin
  -- [adder
  sub <= '0' when op = ALU_ADD else '1';
  sum <= ('0' & unsigned(a)) + ('0' & unsigned(b xor (31 downto 0 => sub)))
         + ("" & sub);
  -- without a carry, a was smaller; different signs decide by themselves
  lt  <= not sum(32) when op = ALU_SLTU or a(31) = b(31) else a(31);
  -- ]adder

  -- [shifter
  left  <= reversed(a) when op = ALU_SLL else a;
  fill  <= a(31) when op = ALU_SRA else '0';
  wide  <= signed(std_logic_vector'(fill & left));
  moved <= shift_right(wide, to_integer(unsigned(b(4 downto 0))));
  right <= std_logic_vector(moved(31 downto 0));    -- not resize: see text
  -- ]shifter

  -- [result
  with op select y <=
    std_logic_vector(sum(31 downto 0)) when ALU_ADD | ALU_SUB,
    (31 downto 1 => '0') & lt          when ALU_SLT | ALU_SLTU,
    reversed(right)                    when ALU_SLL,
    right                              when ALU_SRL | ALU_SRA,
    a xor b                            when ALU_XOR,
    a or b                             when ALU_OR,
    a and b                            when ALU_AND;
  -- ]result
end architecture;
