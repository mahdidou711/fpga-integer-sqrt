library ieee;
use ieee.std_logic_1164.all;

-- Generic combinational 2-to-1 multiplexer.
-- sel = '1': select a (new operand A for register D).
-- sel = '0': select b (D shifted by two bits).
entity mux2 is
    generic (
        nb_bits : positive := 32
    );
    port (
        a   : in  std_logic_vector(nb_bits-1 downto 0);
        b   : in  std_logic_vector(nb_bits-1 downto 0);
        sel : in  std_logic;
        y   : out std_logic_vector(nb_bits-1 downto 0)
    );
end entity mux2;

architecture rtl of mux2 is
begin
    y <= a when sel = '1' else b;
end architecture rtl;
