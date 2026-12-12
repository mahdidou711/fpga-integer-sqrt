library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


-- Testbench, NOT synthesizable, VHDL-93 compatible.
-- The reference uses the restoring binary square root,
-- different from the non-restoring data path of C1.
entity tb_sqrt_struct_c1_v2_directed is
end entity tb_sqrt_struct_c1_v2_directed;

architecture sim of tb_sqrt_struct_c1_v2_directed is
    constant N : positive := 32;
    constant CLK_PERIOD : time := 20 ns;
    constant TOTAL_CASES : natural := 28;
    constant ZERO_Z : std_logic_vector(N-1 downto 0) := (others => '0');

    signal clk : std_logic := '0';
    signal reset : std_logic := '1';
    signal start : std_logic := '0';
    signal a : std_logic_vector(2*N-1 downto 0) := (others => '0');
    signal result : std_logic_vector(N-1 downto 0);
    signal done : std_logic;
    signal finish_clock : boolean := false;

    -- Independent reference by subtraction of the pairs.
    -- No real type, no floating-point sqrt, no conversion to a 64-bit integer.
    function isqrt_restoring(v : std_logic_vector(2*N-1 downto 0))
        return std_logic_vector is
        variable remainder_v : unsigned(2*N+1 downto 0) := (others => '0');
        variable trial_v     : unsigned(2*N+1 downto 0) := (others => '0');
        variable root_v      : unsigned(N-1 downto 0) := (others => '0');
    begin
        for k in N-1 downto 0 loop
            remainder_v := shift_left(remainder_v, 2);
            remainder_v(1 downto 0) := unsigned(v(2*k+1 downto 2*k));
            trial_v := shift_left(resize(root_v, 2*N+2), 2);
            trial_v(0) := '1';
            root_v := shift_left(root_v, 1);
            if remainder_v >= trial_v then
                remainder_v := remainder_v - trial_v;
                root_v(0) := '1';
            end if;
        end loop;
        return std_logic_vector(root_v);
    end function isqrt_restoring;
begin
    dut : entity work.sqrt_struct_c1_v2
        generic map (n => N)
        port map (
            clk => clk,
            reset => reset,
            start => start,
            A => a,
            result => result,
            done => done
        );

    -- Autonomous clock; stops for Run -All to end naturally.
    clock_gen : process
    begin
        while not finish_clock loop
            clk <= '0';
            wait for CLK_PERIOD/2;
            clk <= '1';
            wait for CLK_PERIOD/2;
        end loop;
        wait;
    end process clock_gen;

    stimulus : process
        procedure run_case(
            signal c : in std_logic;
            signal data_port : out std_logic_vector(2*N-1 downto 0);
            signal start_port : out std_logic;
            signal z_port : in std_logic_vector(N-1 downto 0);
            signal done_port : in std_logic;
            constant input_value : in std_logic_vector(2*N-1 downto 0);
            constant test_number : in natural
        ) is
            variable expected_z : std_logic_vector(N-1 downto 0);
        begin
            expected_z := isqrt_restoring(input_value);

            -- First wait half a period in WAIT, then load A and start.
            wait until falling_edge(c);
            data_port <= input_value;
            start_port <= '1';

            -- E0: A is captured and the state moves from WAIT to COMPUTE.
            wait until rising_edge(c);
            wait for 1 ns;
            start_port <= '0';
            assert done_port = '0'
                report "DIRECTED FAIL cas " & integer'image(test_number) &
                       " : done before calculation" severity failure;

            -- E1..E32: a front iteration, DONE only after E32.
            for iteration in 1 to N loop
                wait until rising_edge(c);
                wait for 1 ns;
                if iteration < N then
                    assert done_port = '0'
                        report "DIRECTED FAIL cas " & integer'image(test_number) &
                               " : done precoce iteration=" & integer'image(iteration)
                        severity failure;
                else
                    assert done_port = '1'
                        report "DIRECTED FAIL cas " & integer'image(test_number) &
                               " : done absent at cycle 32" severity failure;
                    assert z_port = expected_z
                        report "DIRECTED FAIL cas " & integer'image(test_number) &
                               " : incorrect result" severity failure;
                end if;
            end loop;

            -- Start fell back: DONE -> WAIT at the next front.
            wait until rising_edge(c);
            wait for 1 ns;
            assert done_port = '0'
                report "DIRECTED FAIL cas " & integer'image(test_number) &
                       " : done non acquitte" severity failure;
            assert z_port = ZERO_Z
                report "DIRECTED FAIL cas " & integer'image(test_number) &
                       " : Z non remis a zero en WAIT" severity failure;

            report "DIRECTED CASE PASS " & integer'image(test_number)
                severity note;
        end procedure run_case;
    begin
        -- Initialize the FSM and datapath registers.
        reset <= '1';
        start <= '0';
        wait for 3 ns;
        assert done = '0' and result = ZERO_Z
            report "DIRECTED FAIL : reset initial" severity failure;
        wait until falling_edge(clk);
        reset <= '0';

        run_case(clk, a, start, result, done, x"0000000000000000", 1);
        run_case(clk, a, start, result, done, x"0000000000000001", 2);
        run_case(clk, a, start, result, done, x"0000000000000002", 3);
        run_case(clk, a, start, result, done, x"0000000000000003", 4);
        run_case(clk, a, start, result, done, x"0000000000000004", 5);
        run_case(clk, a, start, result, done, x"0000000000000008", 6);
        run_case(clk, a, start, result, done, x"0000000000000009", 7);
        run_case(clk, a, start, result, done, x"000000000000000F", 8);
        run_case(clk, a, start, result, done, x"0000000000000010", 9);
        run_case(clk, a, start, result, done, x"0000000000000011", 10);
        run_case(clk, a, start, result, done, x"0000000000000018", 11);
        run_case(clk, a, start, result, done, x"0000000000000019", 12);
        run_case(clk, a, start, result, done, x"000000000000001A", 13);
        run_case(clk, a, start, result, done, x"000000000000003F", 14);
        run_case(clk, a, start, result, done, x"0000000000000040", 15);
        run_case(clk, a, start, result, done, x"0000000000000041", 16);
        run_case(clk, a, start, result, done, x"0000000000000063", 17);
        run_case(clk, a, start, result, done, x"0000000000000064", 18);
        run_case(clk, a, start, result, done, x"0000000000000090", 19);
        run_case(clk, a, start, result, done, x"00000000FFFFFFFF", 20);
        run_case(clk, a, start, result, done, x"0000000100000000", 21);
        run_case(clk, a, start, result, done, x"4000000000000000", 22);
        run_case(clk, a, start, result, done, x"5555555555555555", 23);
        run_case(clk, a, start, result, done, x"7FFFFFFFFFFFFFFF", 24);
        run_case(clk, a, start, result, done, x"8000000000000000", 25);
        run_case(clk, a, start, result, done, x"AAAAAAAAAAAAAAAA", 26);
        run_case(clk, a, start, result, done, x"FFFFFFFFFFFFFFFE", 27);
        run_case(clk, a, start, result, done, x"FFFFFFFFFFFFFFFF", 28);

        report "DIRECTED PASS - " & integer'image(TOTAL_CASES) &
               " exact integrated calculations, n=32, latency=32 cycles" severity note;
        finish_clock <= true;
        wait;
    end process stimulus;
end architecture sim;
