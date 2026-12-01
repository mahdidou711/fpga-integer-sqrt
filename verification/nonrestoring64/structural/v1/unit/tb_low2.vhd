library ieee;
use ieee.std_logic_1164.all;

-- Check all four values of q.
entity tb_low2 is
end entity tb_low2;

architecture sim of tb_low2 is
    signal q : std_logic_vector(1 downto 0) := "00";
    signal l : std_logic_vector(1 downto 0);
begin
    dut : entity work.low2
        port map (q => q, l => l);

    stim : process
    begin
        q <= "00"; wait for 10 ns;
        assert l = "11" report "LOW2 FAIL for q=00" severity failure;

        q <= "01"; wait for 10 ns;
        assert l = "00" report "LOW2 FAIL for q=01" severity failure;

        q <= "10"; wait for 10 ns;
        assert l = "01" report "LOW2 FAIL for q=10" severity failure;

        q <= "11"; wait for 10 ns;
        assert l = "10" report "LOW2 FAIL for q=11" severity failure;

        report "TB_LOW2 PASS - 4 of 4" severity note;
        wait;
    end process stim;
end architecture sim;
