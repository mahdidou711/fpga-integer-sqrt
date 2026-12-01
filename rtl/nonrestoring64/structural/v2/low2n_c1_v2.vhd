library ieee;
use ieee.std_logic_1164.all;

-- L_inv = NOT L = (-q) modulo 4.
-- Table : q=00 -> 00, 01 -> 11, 10 -> 10, 11 -> 01.
-- Combinational XOR and wiring avoid a physical subtractor.
entity low2n_c1_v2 is
    port (
        q : in  std_logic_vector(1 downto 0);
        l : out std_logic_vector(1 downto 0)
    );
end entity low2n_c1_v2;

architecture rtl of low2n_c1_v2 is
begin
    l(1) <= q(1) xor q(0);
    l(0) <= q(0);
end architecture rtl;
