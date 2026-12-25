library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package rv_pkg is
  -- [types
  subtype word_t is std_logic_vector(31 downto 0);
  subtype reg_t  is std_logic_vector(4 downto 0);

  type alu_t is (ALU_ADD, ALU_SUB, ALU_SLL, ALU_SLT, ALU_SLTU,
                 ALU_XOR, ALU_SRL, ALU_SRA, ALU_OR, ALU_AND);
  type a_sel_t is (A_RS1, A_PC, A_ZERO);
  type wb_t is (WB_ALU, WB_PC4, WB_MEM, WB_MUL, WB_CSR);

  type ctl_t is record
    alu     : alu_t;
    a_sel   : a_sel_t;       -- first operand
    b_imm   : std_logic;     -- second operand: immediate or rs2
    wb      : wb_t;          -- what goes to rd
    rd_we   : std_logic;
    load    : std_logic;
    store   : std_logic;
    branch  : std_logic;     -- the ALU has the target, not the condition
    jump    : std_logic;     -- jal and jalr
    muldiv  : std_logic;
    system  : std_logic;     -- CSR instructions, ecall, ebreak, mret
    illegal : std_logic;
  end record;
  -- ]types

  -- what a core tells the test bench about each finished instruction
  -- [trace
  type trace_t is record
    valid : std_logic;
    pc    : word_t;
    insn  : word_t;
    rd    : reg_t;           -- 0: nothing written
    data  : word_t;
    strb  : std_logic_vector(3 downto 0);   -- 0: no store
    addr  : word_t;
    wdata : word_t;
    trap  : std_logic;
  end record;
  -- ]trace

  constant NOP       : word_t := x"00000013";
  constant MRET_INSN : word_t := x"30200073";
  constant WFI_INSN  : word_t := x"10500073";

  function decode(i : word_t; M_EXT, ZICSR : boolean) return ctl_t;
  function immediate(i : word_t) return word_t;
  function alu(op : alu_t; a, b : word_t) return word_t;
  function condition(f3 : std_logic_vector(2 downto 0); a, b : word_t)
    return std_logic;
  function rd(i : word_t) return reg_t;
  function uses_rs1(i : word_t) return boolean;
  function uses_rs2(i : word_t) return boolean;
  function store_strb(f3, a : std_logic_vector) return std_logic_vector;
  function store_data(f3 : std_logic_vector; d : word_t) return word_t;
  function load_data(f3, a : std_logic_vector; m : word_t) return word_t;
  function misaligned(f3, a : std_logic_vector) return std_logic;
end package;

package body rv_pkg is

  -- [immediate
  function immediate(i : word_t) return word_t is
    variable x : word_t := (others => i(31));    -- the sign fills the rest
  begin
    case i(6 downto 2) is
      when "01101" | "00101" =>                                -- U
        x := i(31 downto 12) & x"000";
      when "11011" =>                                          -- J
        x(20 downto 0) := i(31) & i(19 downto 12) & i(20)
                          & i(30 downto 21) & '0';
      when "11000" =>                                          -- B
        x(12 downto 0) := i(31) & i(7) & i(30 downto 25)
                          & i(11 downto 8) & '0';
      when "01000" =>                                          -- S
        x(11 downto 0) := i(31 downto 25) & i(11 downto 7);
      when others =>                                           -- I
        x(11 downto 0) := i(31 downto 20);
    end case;
    return x;
  end function;
  -- ]immediate

  -- [decode
  function decode(i : word_t; M_EXT, ZICSR : boolean) return ctl_t is
    alias f3 : std_logic_vector(2 downto 0) is i(14 downto 12);
    alias f7 : std_logic_vector(6 downto 0) is i(31 downto 25);
    variable c : ctl_t := (ALU_ADD, A_RS1, '1', WB_ALU, others => '0');
  begin
    case i(6 downto 0) is
      when "0110111" =>                          -- lui
        c.a_sel := A_ZERO;  c.rd_we := '1';
      when "0010111" =>                          -- auipc
        c.a_sel := A_PC;    c.rd_we := '1';
      when "1101111" =>                          -- jal
        c.a_sel := A_PC;    c.rd_we := '1';
        c.jump  := '1';     c.wb := WB_PC4;
      when "1100111" =>                          -- jalr
        c.rd_we := '1';     c.jump := '1';  c.wb := WB_PC4;
        c.illegal := or f3;
      when "1100011" =>                          -- branches
        c.a_sel := A_PC;    c.branch := '1';
        c.illegal := f3(1) and not f3(2);
      when "0000011" =>                          -- loads
        c.rd_we := '1';     c.load := '1';  c.wb := WB_MEM;
        c.illegal := (f3(1) and f3(0)) or (f3(2) and f3(1));
      when "0100011" =>                          -- stores
        c.store := '1';
        c.illegal := f3(2) or (f3(1) and f3(0));
      when "0010011" | "0110011" =>              -- arithmetic
        c.rd_we := '1';
        c.b_imm := not i(5);
        case f3 is
          when "000"  => c.alu := ALU_ADD;
          when "001"  => c.alu := ALU_SLL;
          when "010"  => c.alu := ALU_SLT;
          when "011"  => c.alu := ALU_SLTU;
          when "100"  => c.alu := ALU_XOR;
          when "101"  => c.alu := ALU_SRL;
          when "110"  => c.alu := ALU_OR;
          when others => c.alu := ALU_AND;
        end case;
        if i(5) = '1' or f3 = "001" or f3 = "101" then
          if f7 = "0100000" and f3 = "101" then
            c.alu := ALU_SRA;
          elsif f7 = "0100000" and f3 = "000" and i(5) = '1' then
            c.alu := ALU_SUB;
          elsif f7 = "0000001" and i(5) = '1' and M_EXT then
            c.muldiv := '1';  c.wb := WB_MUL;
          elsif f7 /= "0000000" then
            c.illegal := '1';
          end if;
        end if;
      when "0001111" => null;                    -- fence: nothing to do
      when "1110011" =>                          -- system
        c.system  := '1';   c.wb := WB_CSR;
        c.rd_we   := or f3;
        c.illegal := '0' when ZICSR else '1';
      when others =>
        c.illegal := '1';
    end case;
    if c.illegal then                            -- it must not do anything
      c := (ALU_ADD, A_RS1, '1', WB_ALU, illegal => '1', others => '0');
    end if;
    return c;
  end function;
  -- ]decode

  -- [alu
  function alu(op : alu_t; a, b : word_t) return word_t is
    constant N : natural := to_integer(unsigned(b(4 downto 0)));
  begin
    case op is
      when ALU_ADD  => return std_logic_vector(unsigned(a) + unsigned(b));
      when ALU_SUB  => return std_logic_vector(unsigned(a) - unsigned(b));
      when ALU_SLL  => return std_logic_vector(shift_left(unsigned(a), N));
      when ALU_SRL  => return std_logic_vector(shift_right(unsigned(a), N));
      when ALU_SRA  => return std_logic_vector(shift_right(signed(a), N));
      when ALU_SLT  => return x"0000000" & "000" & (signed(a) ?< signed(b));
      when ALU_SLTU => return x"0000000" & "000"
                              & (unsigned(a) ?< unsigned(b));
      when ALU_XOR  => return a xor b;
      when ALU_OR   => return a or b;
      when ALU_AND  => return a and b;
    end case;
  end function;
  -- ]alu

  -- [condition
  function condition(f3 : std_logic_vector(2 downto 0); a, b : word_t)
    return std_logic is
    variable r : std_logic;
  begin
    case f3(2 downto 1) is
      when "10"   => r := signed(a) ?< signed(b);        -- blt, bge
      when "11"   => r := unsigned(a) ?< unsigned(b);    -- bltu, bgeu
      when others => r := a ?= b;                        -- beq, bne
    end case;
    return r xor f3(0);                 -- the lowest bit inverts
  end function;
  -- ]condition

  function rd(i : word_t) return reg_t is
  begin
    return i(11 downto 7);
  end function;

  -- [uses
  function uses_rs1(i : word_t) return boolean is
  begin                    -- lui, auipc and jal have other bits there
    return i(6 downto 2) /= "01101" and i(6 downto 2) /= "00101"
       and i(6 downto 2) /= "11011";
  end function;

  function uses_rs2(i : word_t) return boolean is
  begin                    -- branches, stores and register arithmetic
    return i(6 downto 2) = "11000" or i(6 downto 2) = "01000"
        or i(6 downto 2) = "01100";
  end function;
  -- ]uses

  -- [store
  function store_strb(f3, a : std_logic_vector) return std_logic_vector is
    alias a2 : std_logic_vector(1 downto 0) is a;
  begin
    case f3(f3'right + 1 downto f3'right) is
      when "00" =>                                             -- sb
        case a2 is
          when "00"   => return std_logic_vector'("0001");
          when "01"   => return std_logic_vector'("0010");
          when "10"   => return std_logic_vector'("0100");
          when others => return std_logic_vector'("1000");
        end case;
      when "01" =>                                             -- sh
        if a2(1) then return std_logic_vector'("1100");
        else          return std_logic_vector'("0011"); end if;
      when others =>  return std_logic_vector'("1111");        -- sw
    end case;
  end function;

  function store_data(f3 : std_logic_vector; d : word_t) return word_t is
  begin
    case f3(f3'right + 1 downto f3'right) is
      when "00"   => return d(7 downto 0) & d(7 downto 0)
                          & d(7 downto 0) & d(7 downto 0);
      when "01"   => return d(15 downto 0) & d(15 downto 0);
      when others => return d;
    end case;
  end function;
  -- ]store

  -- [load
  function load_data(f3, a : std_logic_vector; m : word_t) return word_t is
    alias k  : std_logic_vector(2 downto 0) is f3;
    alias a2 : std_logic_vector(1 downto 0) is a;
    variable h : std_logic_vector(15 downto 0);
    variable b : std_logic_vector(7 downto 0);
    variable x : word_t;
  begin
    h := m(31 downto 16) when a2(1) = '1' else m(15 downto 0);
    b := h(15 downto 8)  when a2(0) = '1' else h(7 downto 0);
    case k(1 downto 0) is
      when "00" =>
        x := (others => b(7) and not k(2));      -- bit 2: without sign
        x(7 downto 0) := b;
      when "01" =>
        x := (others => h(15) and not k(2));
        x(15 downto 0) := h;
      when others => x := m;
    end case;
    return x;
  end function;
  -- ]load

  function misaligned(f3, a : std_logic_vector) return std_logic is
    alias k  : std_logic_vector(2 downto 0) is f3;
    alias a2 : std_logic_vector(1 downto 0) is a;
  begin
    return (k(0) and a2(0)) or (k(1) and (a2(1) or a2(0)));
  end function;
end package body;
