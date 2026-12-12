library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


-- Simulation-only testbench in VHDL-93.
-- The result is compared to a square root calculation restoring.
-- F2 (recovery/removal of asynchronous initialization) remains for Quartus B5.
entity tb_sqrt_struct_c1_v2_protocol is
end entity tb_sqrt_struct_c1_v2_protocol;

architecture sim of tb_sqrt_struct_c1_v2_protocol is
    constant N : positive := 32;
    constant CLK_PERIOD : time := 20 ns;
    constant ZERO_Z : std_logic_vector(N-1 downto 0) := (others => '0');

    signal clk : std_logic := '0';
    signal reset : std_logic := '1';
    signal start : std_logic := '0';
    signal a : std_logic_vector(2*N-1 downto 0) := (others => '0');
    signal result : std_logic_vector(N-1 downto 0);
    signal done : std_logic;
    signal finish_clock : boolean := false;

    -- Independent restoring square-root oracle.
    -- No 64-bit conversion to integer or floating calculation.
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
            clk => clk, reset => reset, start => start,
            A => a, result => result, done => done
        );

    -- Explicit stop: Run -All ends without Tcl command.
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
        variable completed : natural := 0;
        variable expected_z : std_logic_vector(N-1 downto 0);

        -- Reading after stabilization of competing assignments.
        procedure sample_rise(signal c : in std_logic) is
        begin
            wait until rising_edge(c);
            wait for 1 ns;
        end procedure sample_rise;

        -- A transaction and its acquittal: E0 capture A, E1..E32 calculation.
        -- hold_request: start a 1 guard in COMPUTE and DONE.
        -- busy_pulse : additional start pulse during COMPUTE.
        -- change_a: modifies after E0, without touching to D capture.
        procedure run_case(
            signal c : in std_logic;
            signal data_port : out std_logic_vector(2*N-1 downto 0);
            signal request_port : out std_logic;
            signal z_port : in std_logic_vector(N-1 downto 0);
            signal done_port : in std_logic;
            constant input_value : in std_logic_vector(2*N-1 downto 0);
            constant label_case : in string;
            constant hold_request : in boolean;
            constant busy_pulse : in boolean;
            constant change_a : in boolean;
            variable passed_count : inout natural
        ) is
            variable expected : std_logic_vector(N-1 downto 0);
        begin
            expected := isqrt_restoring(input_value);

            -- E0: Demand is stable before the WAIT rising-edge.
            wait until falling_edge(c);
            data_port <= input_value;
            request_port <= '1';
            sample_rise(c);
            if not hold_request then
                request_port <= '0';
            end if;
            assert done_port = '0'
                report "PROTOCOL FAIL " & label_case & " : done active a E0"
                severity failure;

            -- E1..E32: no new acceptance during COMPUTE.
            for k in 1 to N loop
                sample_rise(c);
                if k < N then
                    assert done_port = '0'
                        report "PROTOCOL FAIL " & label_case &
                               " : done precoce to step " & integer'image(k)
                        severity failure;
                else
                    assert done_port = '1'
                        report "PROTOCOL FAIL " & label_case &
                               " : Done absent after E32"
                        severity failure;
                    assert z_port = expected
                        report "PROTOCOL FAIL " & label_case &
                               " : incorrect root at E32"
                        severity failure;
                end if;

                if change_a then
                    if k = 2 then
                        data_port <= (others => '1');
                    elsif k = 10 then
                        data_port <= (others => '0');
                    elsif k = 23 then
                        data_port <= x"8000000000000000";
                    end if;
                end if;

                if busy_pulse then
                    if k = 4 then
                        request_port <= '1';
                    elsif k = 7 then
                        request_port <= '0';
                    end if;
                end if;
            end loop;

            if hold_request then
                -- DONE doesn't end until start stays high,
                -- even if A varies in the following cycles.
                for k in 1 to 5 loop
                    wait until falling_edge(c);
                    if k = 2 then
                        data_port <= (others => '0');
                    elsif k = 4 then
                        data_port <= (others => '1');
                    end if;
                    assert done_port = '1' and z_port = expected
                        report "PROTOCOL FAIL " & label_case &
                               " : DONE not maintained between the fronts"
                        severity failure;
                    sample_rise(c);
                    assert done_port = '1' and z_port = expected
                        report "PROTOCOL FAIL " & label_case &
                               " : DONE not maintained over 5 cycles"
                        severity failure;
                end loop;
                request_port <= '0';
                wait for 2 ns;
                assert done_port = '1' and z_port = expected
                    report "PROTOCOL FAIL " & label_case &
                           " : DONE changes without clock front"
                    severity failure;
            else
                -- Without start, DONE still has to stay active until E33.
                wait until falling_edge(c);
                assert done_port = '1' and z_port = expected
                    report "PROTOCOL FAIL " & label_case &
                           " : unstable result before E33"
                    severity failure;
            end if;

            -- DONE -> WAIT a E33 (or the first front after acquittal).
            sample_rise(c);
            assert done_port = '0'
                report "PROTOCOL FAIL " & label_case &
                       " : done non acquitte en WAIT" severity failure;
            assert z_port = ZERO_Z
                report "PROTOCOL FAIL " & label_case &
                       " : result not erased during WAIT" severity failure;

            passed_count := passed_count + 1;
            report "PROTOCOL TRANSACTION PASS : " & label_case severity note;
        end procedure run_case;
    begin
        -- Reliable start with asynchronous reset imposes.
        reset <= '1';
        start <= '0';
        wait for 3 ns;
        assert done = '0' and result = ZERO_Z
            report "PROTOCOL FAIL : reset initial" severity failure;
        wait until falling_edge(clk);
        reset <= '0';

        -- T1: start pulse sample once.
        run_case(clk,a,start,result,done,x"0000000000000000",
                 "T1 impulsion courte, A=0",false,false,false,completed);
        -- T2: start remains at 1 in COMPUTE/DONE; A can change to DONE.
        run_case(clk,a,start,result,done,x"FFFFFFFFFFFFFFFF",
                 "T2 start maintained and result frozen in DONE",true,false,true,completed);
        -- T3: A changes and a spurious start occurs in COMPUTE
        -- must not replace the calculation already committed.
        run_case(clk,a,start,result,done,x"123456789ABCDEF0",
                 "T3 spurious start and changing A in COMPUTE",false,true,true,completed);
        -- T4 / T5: several consecutive transactions without reset.
        run_case(clk,a,start,result,done,x"0000000000000019",
                 "T4 perfect tile without reset",false,false,false,completed);
        run_case(clk,a,start,result,done,x"0000000100000000",
                 "T5 new transaction after WAIT",false,false,true,completed);

        -- T6 : start that does not cover AN rising-edge is unknown in WAIT.
        wait until falling_edge(clk);
        a <= x"ABCDEF0123456789";
        start <= '1';
        wait for 3 ns;
        start <= '0';
        wait for 3 ns;
        assert done = '0' and result = ZERO_Z
            report "PROTOCOL FAIL T6 : edge not sampled" severity failure;
        for k in 1 to 3 loop
            sample_rise(clk);
            assert done = '0' and result = ZERO_Z
                report "PROTOCOL FAIL T6 : off-front pulse departure"
                severity failure;
        end loop;
        report "PROTOCOL SCENARIO PASS : T6 ignored pulse between clock edges"
            severity note;

        -- T7: start valid after impulse unknown.
        run_case(clk,a,start,result,done,x"8000000000000000",
                 "T7 recovery after impulse unknown",false,false,false,completed);

        -- T8: asynchronous reset in the middle of COMPUTE, between two fronts.
        -- Immediate verification of done and Z, without waiting for the clock.
        wait until falling_edge(clk);
        a <= x"FFFFFFFFFFFFFFFE";
        start <= '1';
        sample_rise(clk); -- E0
        start <= '0';
        assert done = '0' severity failure;
        for k in 1 to 9 loop
            sample_rise(clk);
            assert done = '0'
                report "PROTOCOL FAIL T8 : premature done before reset"
                severity failure;
        end loop;
        wait for 3 ns;
        reset <= '1';
        wait for 2 ns;
        assert done = '0' and result = ZERO_Z
            report "PROTOCOL FAIL T8 : Asynchronous reset in COMPUTE"
            severity failure;
        sample_rise(clk);
        assert done = '0' and result = ZERO_Z
            report "PROTOCOL FAIL T8 : remains non-zero under reset"
            severity failure;
        wait until falling_edge(clk);
        reset <= '0';
        report "PROTOCOL SCENARIO PASS : T8 reset during COMPUTE"
            severity note;

        -- T9: new transaction after interruption by reset.
        run_case(clk,a,start,result,done,x"FEDCBA9876543210",
                 "T9 after reset COMPUTE",false,false,true,completed);

        -- T10: reset asynchronous while DONE=1, start maintained a 1.
        expected_z := isqrt_restoring(x"0123456789ABCDEF");
        wait until falling_edge(clk);
        a <= x"0123456789ABCDEF";
        start <= '1';
        sample_rise(clk); -- E0
        assert done = '0'
            report "PROTOCOL FAIL T10 : done a E0" severity failure;
        for k in 1 to N loop
            sample_rise(clk);
            if k < N then
                assert done = '0'
                    report "PROTOCOL FAIL T10 : precoce done" severity failure;
            else
                assert done = '1' and result = expected_z
                    report "PROTOCOL FAIL T10 : DONE or root is incorrect"
                    severity failure;
            end if;
        end loop;
        sample_rise(clk); -- DONE remains active because start=1
        assert done = '1' and result = expected_z
            report "PROTOCOL FAIL T10 : DONE non conserve" severity failure;
        wait for 3 ns;
        reset <= '1';
        wait for 2 ns;
        assert done = '0' and result = ZERO_Z
            report "PROTOCOL FAIL T10 : DONE asynchronous reset"
            severity failure;
        wait until falling_edge(clk);
        start <= '0';
        sample_rise(clk);
        assert done = '0' and result = ZERO_Z
            report "PROTOCOL FAIL T10 : circuit not held in WAIT under reset"
            severity failure;
        wait until falling_edge(clk);
        reset <= '0';
        report "PROTOCOL SCENARIO PASS : T10 reset during DONE"
            severity note;

        -- T11: A new request is possible after DONE reset.
        run_case(clk,a,start,result,done,x"00000000FFFFFFFF",
                 "T11 recovery after reset DONE",false,false,false,completed);

        -- T12: reset takes priority over start=1 in WAIT.
        wait until falling_edge(clk);
        reset <= '1';
        start <= '1';
        a <= x"0000000000000004";
        wait for 2 ns;
        assert done = '0' and result = ZERO_Z
            report "PROTOCOL FAIL T12 : simultaneous reset and start" severity failure;
        for k in 1 to 2 loop
            sample_rise(clk);
            assert done = '0' and result = ZERO_Z
                report "PROTOCOL FAIL T12 : start accepts under reset"
                severity failure;
        end loop;
        wait until falling_edge(clk);
        start <= '0';
        reset <= '0';
        sample_rise(clk);
        assert done = '0' and result = ZERO_Z
            report "PROTOCOL FAIL T12 : WAIT recovery after reset"
            severity failure;
        report "PROTOCOL SCENARIO PASS : T12 reset takes precedence over start"
            severity note;

        -- T13: Final normal transaction, no new reset.
        run_case(clk,a,start,result,done,x"7FFFFFFFFFFFFFFF",
                 "T13 new start after reset WAIT",false,false,false,completed);

        assert completed = 9
            report "PROTOCOL FAIL : unexpected completed transaction count"
            severity failure;
        report "PROTOCOL PASS - 13 protocol scenarios, 9 complete calculations, " &
               "2 asynchronous resets in COMPUTE/DONE, 32 cycles per calculation"
            severity note;
        finish_clock <= true;
        wait;
    end process stimulus;
end architecture sim;
