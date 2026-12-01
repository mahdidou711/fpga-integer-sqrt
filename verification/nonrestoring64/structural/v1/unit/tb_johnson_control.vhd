library ieee;
use ieee.std_logic_1164.all;

-- Check the complete Johnson sequence at n=32, hold, and asynchronous initialization.
entity tb_johnson_control is
end entity tb_johnson_control;

architecture sim of tb_johnson_control is
    constant N : positive := 32;
    constant M : positive := N / 2;
    constant ZERO_J : std_logic_vector(M-1 downto 0) := (others => '0');
    signal clk : std_logic := '0';
    signal init : std_logic := '0';
    signal ld : std_logic := '0';
    signal last : std_logic;
    signal j_state : std_logic_vector(M-1 downto 0);
begin
    dut : entity work.johnson_control
        generic map (n => N)
        port map (clk => clk, init => init, ld => ld,
                  last => last, j_state => j_state);

    stim : process
        variable expected : std_logic_vector(M-1 downto 0) := (others => '0');
        variable following : std_logic_vector(M-1 downto 0);
        procedure tick(signal c : out std_logic) is
        begin
            c <= '0'; wait for 4 ns;
            c <= '1'; wait for 4 ns;
            c <= '0'; wait for 2 ns;
        end procedure;
    begin
        init <= '1'; wait for 2 ns;
        assert j_state = expected report "JOHNSON FAIL init" severity failure;
        assert last = '0' report "JOHNSON FAIL last init" severity failure;
        init <= '0'; ld <= '1'; wait for 2 ns;

        for step in 0 to N-1 loop
            assert j_state = expected
                report "JOHNSON FAIL and not before " & integer'image(step+1)
                severity failure;
            if step = N-1 then
                assert last = '1'
                    report "JOHNSON FAIL Last absent before last step"
                    severity failure;
            else
                assert last = '0'
                    report "JOHNSON FAIL last premature in step " & integer'image(step+1)
                    severity failure;
            end if;

            -- Pause after five steps: no promotion if ld=0.
            if step = 5 then
                ld <= '0'; tick(clk);
                assert j_state = expected
                    report "JOHNSON FAIL pause ld=0" severity failure;
                ld <= '1'; wait for 1 ns;
            end if;

            following := expected(M-2 downto 0) & (not expected(M-1));
            tick(clk);
            expected := following;
        end loop;

        assert j_state = ZERO_J
            report "JOHNSON FAIL back to zero after 32 steps" severity failure;
        assert last = '0' report "JOHNSON FAIL last after cycle" severity failure;

        -- Asynchronous initialization must interrupt the sequence.
        tick(clk);
        init <= '1'; wait for 2 ns;
        assert j_state = ZERO_J
            report "JOHNSON FAIL asynchronous re-init" severity failure;
        assert last = '0' report "JOHNSON FAIL last after re-init" severity failure;

        report "TB_JOHNSON_CONTROL PASS - 32 steps, last, hold, re-initialization" severity note;
        wait;
    end process stim;
end architecture sim;
