library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


-- VHDL-93, testbench NON synthetisable.
-- Reference independante : algorithme binaire RESTAURATEUR (pas C1).
-- Each calculation compares the integer square root AND the 32 latency cycles.
-- No 64-bit conversion to integer or real is used.
entity tb_sqrt_struct_c1_v2_numeric is
end entity tb_sqrt_struct_c1_v2_numeric;

architecture sim of tb_sqrt_struct_c1_v2_numeric is
    constant N : positive := 32;
    constant CLK_PERIOD : time := 20 ns;
    constant ZERO_Z : std_logic_vector(N-1 downto 0) := (others => '0');
    constant ZERO64 : unsigned(2*N-1 downto 0) := (others => '0');
    constant MAX64 : unsigned(2*N-1 downto 0) := (others => '1');

    constant RANDOM_INPUT_CASES : positive := 2048;
    constant RANDOM_ROOT_CASES : positive := 256;

    signal clk : std_logic := '0';
    signal reset : std_logic := '1';
    signal start : std_logic := '0';
    signal a : std_logic_vector(2*N-1 downto 0) := (others => '0');
    signal result : std_logic_vector(N-1 downto 0);
    signal done : std_logic;
    signal finish_clock : boolean := false;

    function isqrt_restoring(v : std_logic_vector(2*N-1 downto 0))
        return std_logic_vector is
        variable remainder_v : unsigned(2*N+1 downto 0) := (others => '0');
        variable trial_v : unsigned(2*N+1 downto 0) := (others => '0');
        variable root_v : unsigned(N-1 downto 0) := (others => '0');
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

    -- Hexadecimal display only in error messages.
    function hex_of(v : std_logic_vector) return string is
        constant DIGITS : string := "0123456789ABCDEF";
        variable s : string(1 to v'length/4);
        variable nib : unsigned(3 downto 0);
        variable normalized : std_logic_vector(v'length-1 downto 0);
    begin
        normalized := v;
        for k in 0 to v'length/4-1 loop
            nib := unsigned(normalized(v'length-1-4*k downto v'length-4-4*k));
            s(k+1) := DIGITS(to_integer(nib)+1);
        end loop;
        return s;
    end function hex_of;
begin
    dut : entity work.sqrt_struct_c1_v2
        generic map (n => N)
        port map (
            clk => clk, reset => reset, start => start,
            A => a, result => result, done => done
        );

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
        -- Counting after each calculation is actually valid.
        variable passed : natural := 0;
        variable power_a : unsigned(2*N-1 downto 0);
        variable root_v : unsigned(N-1 downto 0);
        variable state64 : unsigned(63 downto 0) := x"9E3779B97F4A7C15";
        variable expected_total : natural := 0;

        procedure run_case(
            signal c : in std_logic;
            signal data_port : out std_logic_vector(2*N-1 downto 0);
            signal start_port : out std_logic;
            signal z_port : in std_logic_vector(N-1 downto 0);
            signal done_port : in std_logic;
            constant input_value : in std_logic_vector(2*N-1 downto 0);
            constant tag : in string;
            variable accepted_count : inout natural
        ) is
            variable expected_z : std_logic_vector(N-1 downto 0);
        begin
            expected_z := isqrt_restoring(input_value);

            -- E0 : echantillonnage de A et passage WAIT -> COMPUTE.
            wait until falling_edge(c);
            data_port <= input_value;
            start_port <= '1';
            wait until rising_edge(c);
            wait for 1 ns;
            start_port <= '0';
            assert done_port = '0'
                report "NUMERIC FAIL " & tag & " A=" & hex_of(input_value) &
                       " : done already active after E0" severity failure;

            -- E1..E32: 32 iterations, done on the last forehead only.
            for iteration in 1 to N loop
                wait until rising_edge(c);
                wait for 1 ns;
                if iteration < N then
                    assert done_port = '0'
                        report "NUMERIC FAIL " & tag & " A=" & hex_of(input_value) &
                               " : done precoce iteration=" & integer'image(iteration)
                        severity failure;
                else
                    assert done_port = '1'
                        report "NUMERIC FAIL " & tag & " A=" & hex_of(input_value) &
                               " : done absent a E32" severity failure;
                    assert z_port = expected_z
                        report "NUMERIC FAIL " & tag & " A=" & hex_of(input_value) &
                               " : Z obtenu=" & hex_of(z_port) &
                               " expected=" & hex_of(expected_z)
                        severity failure;
                end if;
            end loop;

            -- start falls from E0 : DONE -> WAIT at the next front.
            wait until rising_edge(c);
            wait for 1 ns;
            assert done_port = '0'
                report "NUMERIC FAIL " & tag & ": done remains active after E33"
                severity failure;
            assert z_port = ZERO_Z
                report "NUMERIC FAIL " & tag & ": Z non reinitialise en WAIT"
                severity failure;
            accepted_count := accepted_count + 1;
        end procedure run_case;

        procedure test_root_neighbors(
            constant r : in unsigned(N-1 downto 0);
            constant tag : in string;
            variable accepted_count : inout natural
        ) is
            variable sq : unsigned(2*N-1 downto 0);
        begin
            -- The multiplication of two unsigned 32 bits returns 64 bits.
            sq := r * r;
            if sq /= ZERO64 then
                run_case(clk, a, start, result, done,
                         std_logic_vector(sq-1), tag & " square-1", accepted_count);
            end if;
            run_case(clk, a, start, result, done,
                     std_logic_vector(sq), tag & " square", accepted_count);
            if sq /= MAX64 then
                run_case(clk, a, start, result, done,
                         std_logic_vector(sq+1), tag & " square+1", accepted_count);
            end if;
        end procedure test_root_neighbors;

        procedure advance_xorshift64(variable s : inout unsigned(63 downto 0)) is
        begin
            -- Graine non nulle. Sequence deterministe et reproductible.
            s := s xor shift_left(s, 13);
            s := s xor shift_right(s, 7);
            s := s xor shift_left(s, 17);
        end procedure advance_xorshift64;
    begin
        reset <= '1';
        start <= '0';
        wait for 3 ns;
        assert done = '0' and result = ZERO_Z
            report "NUMERIC FAIL : reset initial" severity failure;
        wait until falling_edge(clk);
        reset <= '0';

        -- Group 1: exhaust all operands from 0 through 255.
        for k in 0 to 255 loop
            run_case(clk, a, start, result, done,
                     std_logic_vector(to_unsigned(k, 2*N)),
                     "A faible", passed);
        end loop;
        report "NUMERIC GROUP PASS : 256 exhaustive small operands" severity note;

        -- Group 2: 64-bit patterns and large boundary values.
        run_case(clk,a,start,result,done,x"00000000FFFFFFFF","reason",passed);
        run_case(clk,a,start,result,done,x"0000000100000000","reason",passed);
        run_case(clk,a,start,result,done,x"0000FFFFFFFF0000","reason",passed);
        run_case(clk,a,start,result,done,x"00FF00FF00FF00FF","reason",passed);
        run_case(clk,a,start,result,done,x"0101010101010101","reason",passed);
        run_case(clk,a,start,result,done,x"0123456789ABCDEF","reason",passed);
        run_case(clk,a,start,result,done,x"13579BDF2468ACE0","reason",passed);
        run_case(clk,a,start,result,done,x"3333333333333333","reason",passed);
        run_case(clk,a,start,result,done,x"4000000000000000","reason",passed);
        run_case(clk,a,start,result,done,x"5555555555555555","reason",passed);
        run_case(clk,a,start,result,done,x"7FFFFFFFFFFFFFFF","reason",passed);
        run_case(clk,a,start,result,done,x"8000000000000000","reason",passed);
        run_case(clk,a,start,result,done,x"AAAAAAAAAAAAAAAA","reason",passed);
        run_case(clk,a,start,result,done,x"CCCCCCCCCCCCCCCC","reason",passed);
        run_case(clk,a,start,result,done,x"DEADBEEFCAFEBABE","reason",passed);
        run_case(clk,a,start,result,done,x"FEDCBA9876543210","reason",passed);
        run_case(clk,a,start,result,done,x"FFFFFFFE00000000","reason",passed);
        run_case(clk,a,start,result,done,x"FFFFFFFE00000001","reason",passed);
        run_case(clk,a,start,result,done,x"FFFFFFFE00000002","reason",passed);
        run_case(clk,a,start,result,done,x"FFFFFFFFFFFFFFFE","reason",passed);
        run_case(clk,a,start,result,done,x"FFFFFFFFFFFFFFFF","reason",passed);
        report "NUMERIC GROUP PASS : 21 extreme 64-bit patterns" severity note;

        -- Group 3: transitions around each 2^k (k=0.63).
        for k in 0 to 63 loop
            power_a := shift_left(to_unsigned(1, 2*N), k);
            run_case(clk,a,start,result,done,
                     std_logic_vector(power_a-1),"2^k-1",passed);
            run_case(clk,a,start,result,done,
                     std_logic_vector(power_a),"2^k",passed);
            run_case(clk,a,start,result,done,
                     std_logic_vector(power_a+1),"2^k+1",passed);
        end loop;
        report "NUMERIC GROUP PASS : 192 power-of-two boundaries" severity note;

        -- Group 4: Neighborhoods of Root Squares 0.63.
        for k in 0 to 63 loop
            test_root_neighbors(to_unsigned(k,N),"small square",passed);
        end loop;
        report "NUMERIC GROUP PASS : 191 neighbourhoods of small squares" severity note;

        -- Group 5: roots 2^k-1, 2^k, 2^k+1 (k=1..31).
        for k in 1 to 31 loop
            root_v := shift_left(to_unsigned(1,N), k);
            test_root_neighbors(root_v-1,"square near 2^k-1",passed);
            test_root_neighbors(root_v,  "square close to 2^k",passed);
            test_root_neighbors(root_v+1,"tile close to 2^k+1",passed);
        end loop;
        report "NUMERIC GROUP PASS : 279 square boundaries for roots near powers of two" severity note;

        -- Group 6: largest roots and values around 2^31.
        test_root_neighbors(x"7FFFFFFE","large root",passed);
        test_root_neighbors(x"7FFFFFFF","large root",passed);
        test_root_neighbors(x"80000000","large root",passed);
        test_root_neighbors(x"80000001","large root",passed);
        test_root_neighbors(x"FFFFFFFD","large root",passed);
        test_root_neighbors(x"FFFFFFFE","large root",passed);
        test_root_neighbors(x"FFFFFFFF","large root",passed);
        report "NUMERIC GROUP PASS : 21 large square neighbourhoods" severity note;

        -- Group 7: 2,048 pseudorandom 64-bit words from a fixed seed.
        for k in 1 to RANDOM_INPUT_CASES loop
            advance_xorshift64(state64);
            run_case(clk,a,start,result,done,
                     std_logic_vector(state64),"A",passed);
            if (k mod 256) = 0 then
                report "NUMERIC PROGRESSION : " & integer'image(k) &
                       " / 2048 mots aleatoires" severity note;
            end if;
        end loop;
        report "NUMERIC GROUP PASS : 2048 pseudorandom 64-bit words" severity note;

        -- Group 8: 256 pseudorandom roots, each with operands r^2-1, r^2, r^2+1.
        for k in 1 to RANDOM_ROOT_CASES loop
            advance_xorshift64(state64);
            test_root_neighbors(state64(N-1 downto 0),
                                "aleatory root tile",passed);
        end loop;
        report "NUMERIC GROUP PASS : 768 neighbors of pseudorandom squares" severity note;

        -- Expected number: 256 + 21 + 192 + 191 + 279 + 21 + 2048 + 768.
        expected_total := 3776;
        assert passed = expected_total
            report "NUMERIC FAIL : case count " & integer'image(passed) &
                   " expected=" & integer'image(expected_total)
            severity failure;

        report "NUMERIC PASS - " & integer'image(passed) &
               " correct calculations, n=32, latency=32 cycles, " &
               "independent restoring reference" severity note;
        finish_clock <= true;
        wait;
    end process stimulus;
end architecture sim;
