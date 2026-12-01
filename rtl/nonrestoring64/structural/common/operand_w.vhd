library ieee;
use ieee.std_logic_1164.all;

-- Generate W for the single adder.
-- q is the two-bit slice D(2*n-1 downto 2*n-2).
-- W(0) = q(1) OR q(0).
-- For i >= 1: W(i) = Z(i) XOR Z(0).
-- Only OR and XOR gates are required.
entity operand_w is
    generic (
        n : positive := 32
    );
    port (
        z : in  std_logic_vector(n-1 downto 0);
        q : in  std_logic_vector(1 downto 0);
        w : out std_logic_vector(n-1 downto 0)
    );
end entity operand_w;

architecture rtl of operand_w is
begin
    -- Low bit: c = (q /= "00"), expressed without a comparator.
    w(0) <= q(1) or q(0);

    -- Other bits: choose Z or its complement according to Z(0).
    gen_upper_bits : for i in 1 to n-1 generate
        w(i) <= z(i) xor z(0);
    end generate gen_upper_bits;
end architecture rtl;
