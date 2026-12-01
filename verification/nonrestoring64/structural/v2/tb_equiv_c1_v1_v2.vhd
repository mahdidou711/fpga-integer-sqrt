library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Equivalence cycle by cycle of observable outputs (VHDL-93).
-- Compare Z and done even during WAIT, COMPUTE, DONE, reset and re-arming.
-- Does not give any evidence on inaccessible internal states: the test is complementary.
entity tb_equiv_c1_v1_v2 is
end entity tb_equiv_c1_v1_v2;

architecture sim of tb_equiv_c1_v1_v2 is
    constant n : positive := 32;
    constant tclk : time := 20 ns;
    signal clk : std_logic := '0';
    signal reset : std_logic := '1';
    signal start : std_logic := '0';
    signal a : std_logic_vector(2*n-1 downto 0) := (others => '0');
    signal z1, z2 : std_logic_vector(n-1 downto 0);
    signal done1, done2 : std_logic;
    signal stop_clock : boolean := false;
begin
    dut_v1 : entity work.sqrt_struct_c1
        generic map (n=>n)
        port map (clk=>clk, reset=>reset, start=>start, A=>a, result=>z1, done=>done1);
    dut_v2 : entity work.sqrt_struct_c1_v2
        generic map (n=>n)
        port map (clk=>clk, reset=>reset, start=>start, A=>a, result=>z2, done=>done2);

    clock_gen : process
    begin
        while not stop_clock loop
            clk <= '0'; wait for tclk/2;
            clk <= '1'; wait for tclk/2;
        end loop;
        wait;
    end process;

    stimulus : process
        variable state64 : unsigned(63 downto 0) := x"9E3779B97F4A7C15";
        variable cases_ok : natural := 0;

        procedure sample_equal(constant location : in string) is
        begin
            wait for 1 ns;
            assert done1 = done2
                report "V1/V2 done diverge : " & location severity failure;
            assert z1 = z2
                report "V1/V2 result diverge : " & location severity failure;
        end procedure;

        procedure next_random(variable st : inout unsigned(63 downto 0)) is
        begin
            st := st xor shift_left(st, 13);
            st := st xor shift_right(st, 7);
            st := st xor shift_left(st, 17);
        end procedure;

        procedure run_case(constant input_v : in std_logic_vector(63 downto 0)) is
        begin
            wait until falling_edge(clk);
            a <= input_v;
            start <= '1';
            wait until rising_edge(clk); sample_equal("capture E0");
            start <= '0';
            for k in 1 to n loop
                wait until rising_edge(clk); sample_equal("compute");
                if k < n then
                    assert done1 = '0' severity failure;
                else
                    assert done1 = '1' severity failure;
                end if;
            end loop;
            for k in 1 to 2 loop
                wait until falling_edge(clk);
                a <= (others => '1');
                sample_equal("hold DONE");
            end loop;
            wait until rising_edge(clk); sample_equal("retour WAIT");
            assert done1 = '0' severity failure;
            cases_ok := cases_ok + 1;
        end procedure;
    begin
        reset <= '1';
        wait for 3 ns;
        sample_equal("reset initial");
        wait until falling_edge(clk);
        reset <= '0';

        run_case(x"0000000000000000");
        run_case(x"0000000000000001");
        run_case(x"0000000000000019");
        run_case(x"FFFFFFFFFFFFFFFF");
        run_case(x"8000000000000000");
        run_case(x"0123456789ABCDEF");
        for k in 1 to 1000 loop
            next_random(state64);
            run_case(std_logic_vector(state64));
        end loop;

        -- Asynchronous reset during calculation (off-front).
        wait until falling_edge(clk);
        a <= x"ABCDEF0123456789";
        start <= '1';
        wait until rising_edge(clk); sample_equal("start before async reset");
        start <= '0';
        for k in 1 to 5 loop
            wait until rising_edge(clk); sample_equal("before async reset");
        end loop;
        wait until falling_edge(clk);
        reset <= '1';
        sample_equal("assert async reset");
        reset <= '0';
        sample_equal("deassert async reset");
        report "C1 V1/V2 EQUIVALENCE PASS: " & integer'image(cases_ok) &
               " transactions + asynchronous reset" severity note;
        stop_clock <= true;
        wait;
    end process;
end architecture sim;
