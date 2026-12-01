library ieee;
use ieee.std_logic_1164.all;

-- Verify Init priority, rising-edge load, and hold.
entity tb_reg is
end entity tb_reg;

architecture sim of tb_reg is
    signal clk : std_logic := '0';
    signal init : std_logic := '0';
    signal ld : std_logic := '0';
    signal e : std_logic_vector(7 downto 0) := (others => '0');
    signal s : std_logic_vector(7 downto 0);
begin
    dut : entity work.reg
        generic map (nb_bits => 8)
        port map (
            Init => init,
            init_value => x"A5",
            ld => ld,
            clk => clk,
            E => e,
            S => s
        );

    stim : process
        procedure tick(signal c : out std_logic) is
        begin
            c <= '0'; wait for 4 ns;
            c <= '1'; wait for 4 ns;
            c <= '0'; wait for 2 ns;
        end procedure;
    begin
        init <= '1'; wait for 2 ns;
        assert s = x"A5" report "REG FAIL asynchronous init" severity failure;

        ld <= '1'; e <= x"55";
        tick(clk);
        assert s = x"A5" report "REG FAIL Priority Init" severity failure;

        init <= '0'; ld <= '0'; e <= x"12";
        tick(clk);
        assert s = x"A5" report "REG FAIL hold ld=0" severity failure;

        ld <= '1';
        tick(clk);
        assert s = x"12" report "REG FAIL synchronous loading" severity failure;

        e <= x"34"; wait for 2 ns;
        assert s = x"12" report "REG FAIL Off-front E modification" severity failure;

        tick(clk);
        assert s = x"34" report "REG FAIL nouveau front" severity failure;

        init <= '1'; wait for 2 ns;
        assert s = x"A5" report "REG FAIL re-init between fronts" severity failure;

        report "TB_REG PASS - asynchronous init, priority, load and hold" severity note;
        wait;
    end process stim;
end architecture sim;
