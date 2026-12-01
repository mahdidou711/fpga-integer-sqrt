library ieee;
use ieee.std_logic_1164.all;

-- Verify Moore outputs and state transitions.
entity tb_sqrt_control is
end entity tb_sqrt_control;

architecture sim of tb_sqrt_control is
    signal clk : std_logic := '0';
    signal reset : std_logic := '0';
    signal start : std_logic := '0';
    signal last : std_logic := '0';
    signal sel_d, ld_d, init_dp, ld_r, ld_z, ld_j, done : std_logic;
begin
    dut : entity work.sqrt_control
        port map (
            clk => clk, reset => reset, start => start, last => last,
            sel_d => sel_d, ld_d => ld_d, init_dp => init_dp,
            ld_r => ld_r, ld_z => ld_z, ld_j => ld_j, done => done
        );

    stim : process
        procedure tick(signal c : out std_logic) is
        begin
            c <= '0'; wait for 4 ns;
            c <= '1'; wait for 4 ns;
            c <= '0'; wait for 2 ns;
        end procedure;
        procedure check_outputs(
            constant phase_name : in string;
            constant v_init : in std_logic;
            constant v_ld_d : in std_logic;
            constant v_compute : in std_logic;
            constant v_done : in std_logic
        ) is
        begin
            assert init_dp = v_init report phase_name & ": init_dp" severity failure;
            assert sel_d = v_init report phase_name & ": sel_d" severity failure;
            assert ld_d = v_ld_d report phase_name & ": ld_d" severity failure;
            assert ld_r = v_compute report phase_name & ": ld_r" severity failure;
            assert ld_z = v_compute report phase_name & ": ld_z" severity failure;
            assert ld_j = v_compute report phase_name & ": ld_j" severity failure;
            assert done = v_done report phase_name & ": done" severity failure;
        end procedure;
    begin
        reset <= '1'; wait for 2 ns;
        check_outputs("WAIT after reset", '1', '1', '0', '0');
        reset <= '0'; wait for 2 ns;
        check_outputs("WAIT maintained", '1', '1', '0', '0');

        tick(clk);
        check_outputs("WAIT without start", '1', '1', '0', '0');

        start <= '1'; tick(clk);
        check_outputs("COMPUTE", '0', '1', '1', '0');

        start <= '0'; last <= '0'; tick(clk);
        check_outputs("COMPUTE ignores start", '0', '1', '1', '0');

        last <= '1'; tick(clk);
        check_outputs("DONE after last", '0', '0', '0', '1');

        start <= '1'; last <= '0'; tick(clk);
        check_outputs("DONE maintained if start=1", '0', '0', '0', '1');

        start <= '0'; tick(clk);
        check_outputs("WAIT after acquittal", '1', '1', '0', '0');

        start <= '1'; tick(clk);
        check_outputs("COMPUTE nouveau depart", '0', '1', '1', '0');

        reset <= '1'; wait for 2 ns;
        check_outputs("WAIT reset during COMPUTE", '1', '1', '0', '0');

        report "TB_SQRT_CONTROL PASS - FSM, control signals, start, last, reset" severity note;
        wait;
    end process stim;
end architecture sim;
