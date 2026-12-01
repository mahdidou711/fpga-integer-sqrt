library ieee;
use ieee.std_logic_1164.all;

-- Two low-order bits of the next remainder R.
-- L = (q - 1) mod 4 for a two-bit q.
-- Table : q=00 -> L=11 ; 01 -> 00 ; 10 -> 01 ; 11 -> 10.
-- The logic uses XOR and NOT gates.
entity low2 is
    port (
        q : in  std_logic_vector(1 downto 0);
        l : out std_logic_vector(1 downto 0)
    );
end entity low2;

architecture rtl of low2 is
begin
    l(1) <= not (q(1) xor q(0));
    l(0) <= not q(0);
end architecture rtl;
