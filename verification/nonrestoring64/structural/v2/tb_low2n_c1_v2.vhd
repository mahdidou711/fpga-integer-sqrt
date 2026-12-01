library ieee;
use ieee.std_logic_1164.all;

-- Check all four patterns for the complemented low bits.
entity tb_low2n_c1_v2 is
end entity tb_low2n_c1_v2;

architecture sim of tb_low2n_c1_v2 is
    signal q : std_logic_vector(1 downto 0) := "00";
    signal l : std_logic_vector(1 downto 0);
begin
    dut : entity work.low2n_c1_v2 port map (q=>q,l=>l);
    process
    begin
        q <= "00"; wait for 1 ns;
        assert l = "00" report "V2 low2n FAIL q=00" severity failure;
        q <= "01"; wait for 1 ns;
        assert l = "11" report "V2 low2n FAIL q=01" severity failure;
        q <= "10"; wait for 1 ns;
        assert l = "10" report "V2 low2n FAIL q=10" severity failure;
        q <= "11"; wait for 1 ns;
        assert l = "01" report "V2 low2n FAIL q=11" severity failure;
        report "V2 low2n PASS: all four patterns" severity note;
        wait;
    end process;
end architecture sim;
