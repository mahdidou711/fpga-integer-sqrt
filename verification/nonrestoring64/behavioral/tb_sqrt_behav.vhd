library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_sqrt_behav is
end entity tb_sqrt_behav;


architecture test of tb_sqrt_behav is

    constant n : positive := 32;

    constant CLK_PERIOD : time := 20 ns;

    signal clk    : std_logic := '0';
    signal reset  : std_logic := '1';
    signal start  : std_logic := '0';

    signal A      : std_logic_vector(2*n-1 downto 0)
                    := (others => '0');

    signal result : std_logic_vector(n-1 downto 0);
    signal done   : std_logic;

begin

    --------------------------------------------------------------------
    -- DUT
    --------------------------------------------------------------------
    dut : entity work.sqrt_behav
        generic map (
            n => n
        )
        port map (
            clk    => clk,
            reset  => reset,
            start  => start,
            A      => A,
            result => result,
            done   => done
        );


    --------------------------------------------------------------------
    -- Clock
    --------------------------------------------------------------------
    clock_process : process
    begin
        clk <= '0';
        wait for CLK_PERIOD / 2;

        clk <= '1';
        wait for CLK_PERIOD / 2;
    end process;


    --------------------------------------------------------------------
    -- Stimuli and verifications
    --------------------------------------------------------------------
    stimulus_process : process

        ----------------------------------------------------------------
        -- Complete transaction: launch, latency verification,
        -- Verification of the result, then acquittal.
        --
        -- Numbering of the clock fronts used below:
        --   E0       : front qui echantillonne start = '1' en WAIT
        --              (loading of registers, no iteration);
        --   E1..E32: n = 32 iterations (one per front);
        --   done = '1' is visible after E32.
        -- The samples are read 1 ns after each rising front.
        ----------------------------------------------------------------
        procedure test_value (
            constant input_value    : in std_logic_vector(63 downto 0);
            constant expected_value : in std_logic_vector(31 downto 0);
            constant test_name      : in string
        ) is
        begin

            -- Presentation of the operator and calculation request.
            A     <= input_value;
            start <= '1';

            -- E0: loading; done must still be a '0'.
            wait until rising_edge(clk);
            wait for 1 ns;

            assert done = '0'
                report "FAIL E0 : " & test_name
                severity failure;

            -- E1 a E32 : exactement n iterations ;
            -- done must only pass '1' after the last.
            for cycle in 1 to n loop

                wait until rising_edge(clk);
                wait for 1 ns;

                if cycle < n then

                    assert done = '0'
                        report "FAIL : done too tot, cycle "
                               & integer'image(cycle)
                               & " : " & test_name
                        severity failure;

                else

                    assert done = '1'
                        report "FAIL : done absent at cycle "
                               & integer'image(cycle)
                               & " : " & test_name
                        severity failure;

                end if;

            end loop;

            -- Valid result of that done = '1'.
            assert result = expected_value
                report "FAIL RESULT : " & test_name
                severity failure;

            -- Deassert start to return the FSM to WAIT.
            -- done fell to '0' (not more than 3 waiting periods).
            start <= '0';

            wait until done = '0' for 3 * CLK_PERIOD;

            assert done = '0'
                report "FAIL TIMEOUT ACQUITTEMENT: " & test_name
                severity failure;

            wait until falling_edge(clk);

            report "PASS : " & test_name
                   & " | 32 cycles verified"
                severity note;

        end procedure;

    begin

        ----------------------------------------------------------------
        -- Reset initial
        ----------------------------------------------------------------
        reset <= '1';
        start <= '0';
        A     <= (others => '0');

        wait for 2 * CLK_PERIOD;

        reset <= '0';

        wait until falling_edge(clk);


        ----------------------------------------------------------------
        -- Reference test set
        ----------------------------------------------------------------

        test_value(
            x"0000000000000000",
            x"00000000",
            "sqrt(0) = 0"
        );

        test_value(
            x"0000000000000001",
            x"00000001",
            "sqrt(1) = 1"
        );

        test_value(
            x"000000000000000F",
            x"00000003",
            "sqrt(15) = 3"
        );

        test_value(
            x"0000000000000200",
            x"00000016",
            "sqrt(512) = 22"
        );

        test_value(
            x"0000000047386231",
            x"00008707",
            "sqrt(1194877489) = 34567"
        );

        test_value(
            x"00000000FFFFFFFF",
            x"0000FFFF",
            "sqrt(4294967295) = 65535"
        );

        -- Larger 64-bit entry.
        test_value(
            x"FFFFFFFFFFFFFFFF",
            x"FFFFFFFF",
            "sqrt(2^64-1) = 2^32-1"
        );

        -- Larger, perfect, representative tile.
        test_value(
            x"FFFFFFFE00000001",
            x"FFFFFFFF",
            "sqrt((2^32-1)^2) = 2^32-1"
        );


        ----------------------------------------------------------------
        -- Additional limit values: small integers around
        -- perfect squares, power of 2 and last non-square under
        -- (2^32-1)^2.
        ----------------------------------------------------------------

        test_value(
            x"0000000000000002",
            x"00000001",
            "sqrt(2) = 1"
        );

        test_value(
            x"0000000000000003",
            x"00000001",
            "sqrt(3) = 1"
        );

        test_value(
            x"0000000000000004",
            x"00000002",
            "sqrt(4) = 2"
        );

        test_value(
            x"0000000000000008",
            x"00000002",
            "sqrt(8) = 2"
        );

        test_value(
            x"0000000000000009",
            x"00000003",
            "sqrt(9) = 3"
        );

        test_value(
            x"0000000000000018",
            x"00000004",
            "sqrt(24) = 4"
        );

        test_value(
            x"0000000000000019",
            x"00000005",
            "sqrt(25) = 5"
        );

        test_value(
            x"0000000100000000",
            x"00010000",
            "sqrt(2^32) = 65536"
        );

        test_value(
            x"FFFFFFFE00000000",
            x"FFFFFFFE",
            "sqrt((2^32-1)^2-1) = 2^32-2"
        );


        ----------------------------------------------------------------
        -- Start/Done Protocol
        --
        -- Verify that A and start are unknown during COMPUTE, that done
        -- and results are maintained as long as start = '1' in DONE, and
        -- done falls a cycle after the start return to '0'.
        ----------------------------------------------------------------

        report "BEGIN START_DONE: start/done protocol"
            severity note;

        -- Operation sqrt(25) = 5.
        A     <= x"0000000000000019";
        start <= '1';

        -- E0: loading of A.
        wait until rising_edge(clk);
        wait for 1 ns;

        assert done = '0'
            report "START_DONE : done active a E0"
            severity failure;

        -- During COMPUTE, A and start are modified: the calculation must
        -- use the operand captured at E0.
        A     <= x"FFFFFFFFFFFFFFFF";
        start <= '0';

        -- E1 a E32 : 32 iterations.
        for cycle in 1 to n loop

            wait until rising_edge(clk);
            wait for 1 ns;

            -- start ironse a '1' pendant COMPUTE (after E1).
            if cycle = 1 then
                start <= '1';
            end if;

            if cycle < n then
                assert done = '0'
                    report "START_DONE : done premature"
                    severity failure;
            else
                assert done = '1'
                    report "START_DONE : done absent a E32"
                    severity failure;
            end if;

        end loop;

        assert result = x"00000005"
            report "START_DONE : Modified during COMPUTE"
            severity failure;

        -- start held at '1' for three cycles in DONE: done and
        -- result doivent rester stables.
        for k in 1 to 3 loop

            wait until rising_edge(clk);
            wait for 1 ns;

            assert done = '1'
                report "START_DONE : done not maintained"
                severity failure;

            assert result = x"00000005"
                report "START_DONE : result not maintained"
                severity failure;

        end loop;

        -- Acquittment : start ironse a '0'.
        start <= '0';

        -- First front: DONE -> WAIT, done remains at '1'.
        wait until rising_edge(clk);
        wait for 1 ns;

        assert done = '1'
            report "START_DONE : done falls too soon"
            severity failure;

        -- Next front: in WAIT, done is given to '0'.
        wait until rising_edge(clk);
        wait for 1 ns;

        assert done = '0'
            report "START_DONE : done non desactive"
            severity failure;

        -- The circuit must accept a new operation.
        wait until falling_edge(clk);

        test_value(
            x"0000000000000024",
            x"00000006",
            "START_DONE : restart sqrt(36) = 6"
        );

        report "PASS START_DONE: start/done protocol"
            severity note;


        ----------------------------------------------------------------
        -- Asynchronous reset during COMPUTE
        --
        -- The calculation is interrupted after 5 iterations; no result
        -- must not appear and a new operation must be
        -- acceptee.
        ----------------------------------------------------------------

        report "BEGIN RESET_DURING_COMPUTE: reset during COMPUTE"
            severity note;

        -- Operation sqrt(144) = 12.
        A     <= x"0000000000000090";
        start <= '1';

        -- E0: loading.
        wait until rising_edge(clk);
        wait for 1 ns;

        assert done = '0'
            report "RESET_DURING_COMPUTE : done active a E0"
            severity failure;

        start <= '0';

        -- Five of the 32 iterations.
        for cycle in 1 to 5 loop
            wait until rising_edge(clk);
            wait for 1 ns;

            assert done = '0'
                report "RESET_DURING_COMPUTE : done premature"
                severity failure;
        end loop;

        -- Reset asynchronous: done, already a zero, must stay there.
        -- The test does not measure a done transition from 1 to 0.
        reset <= '1';
        wait for 1 ns;

        assert done = '0'
            report "RESET_DURING_COMPUTE : done non remis a zero"
            severity failure;

        -- Reset maintained for two periods.
        wait for 2 * CLK_PERIOD;

        assert done = '0'
            report "RESET_DURING_COMPUTE : done active during reset"
            severity failure;

        -- Release of the reset on a downward front.
        wait until falling_edge(clk);
        reset <= '0';

        -- Without a new start, no result must come.
        for cycle in 1 to 3 loop
            wait until rising_edge(clk);
            wait for 1 ns;

            assert done = '0'
                report "RESET_DURING_COMPUTE : calculation not abandoned"
                severity failure;
        end loop;

        -- A new calculation must be accepted.
        wait until falling_edge(clk);

        test_value(
            x"00000000000000C4",
            x"0000000E",
            "RESET_DURING_COMPUTE : restart after reset, sqrt(196) = 14"
        );

        report "PASS RESET_DURING_COMPUTE: reset during COMPUTE"
            severity note;


        ----------------------------------------------------------------
        -- Fin
        ----------------------------------------------------------------
        report "BEHAVIORAL TESTS PASS"
            severity note;

        wait;

    end process;

end architecture test;
