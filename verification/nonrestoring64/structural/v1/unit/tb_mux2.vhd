library ieee;
use ieee.std_logic_1164.all;

-- COMPONENTS: selection A/B et mise a jour combinatoire.
entity tb_mux2 is
end entity tb_mux2;

architecture sim of tb_mux2 is
    signal a, b, y : std_logic_vector(7 downto 0) := (others => '0');
    signal sel : std_logic := '0';
begin
    dut : entity work.mux2
        generic map (nb_bits => 8)
        port map (a => a, b => b, sel => sel, y => y);

    stim : process
    begin
        a <= x"A5"; b <= x"3C"; sel <= '1'; wait for 10 ns;
        assert y = x"A5" report "MUX2 FAIL selection A" severity failure;

        sel <= '0'; wait for 10 ns;
        assert y = x"3C" report "MUX2 FAIL selection B" severity failure;

        b <= x"F0"; wait for 10 ns;
        assert y = x"F0" report "MUX2 FAIL mise a jour B" severity failure;

        a <= x"01"; sel <= '1'; wait for 10 ns;
        assert y = x"01" report "MUX2 FAIL mise a jour A" severity failure;

        report "TB_MUX2 PASS - 4 of 4" severity note;
        wait;
    end process stim;
end architecture sim;
