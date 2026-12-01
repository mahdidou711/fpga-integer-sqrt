library ieee;
use ieee.std_logic_1164.all;

-- The structural top connects the controller, Johnson counter, and datapath.
-- Unsigned operand A is 2*n bits and the integer root is n bits.
-- The top adds no arithmetic or storage.
entity sqrt_struct_c1_v2 is
    generic (
        n : positive := 32
    );
    port (
        clk    : in  std_logic;
        reset  : in  std_logic;  -- asynchronous reset active a '1'
        start  : in  std_logic;  -- accept at the rising edge in WAIT
        A      : in  std_logic_vector(2*n-1 downto 0);
        result : out std_logic_vector(n-1 downto 0);
        done   : out std_logic   -- '1' during DONE
    );
end entity sqrt_struct_c1_v2;

architecture structural of sqrt_struct_c1_v2 is
    -- The FSM drives all control signals.
    signal sel_d_s, ld_d_s, init_dp_s : std_logic;
    signal ld_r_s, ld_z_s, ld_j_s     : std_logic;
    signal last_s                      : std_logic;
begin
    -- The structural datapath requires even n >= 4.
    check_generic : assert (n >= 4) and ((n mod 2) = 0)
        report "sqrt_struct_c1_v2 : n must be even and at least 4"
        severity failure;

    -- Moore controller states: WAIT, COMPUTE, DONE.
    -- init_dp_s asynchronously initializes the datapath.
    u_control : entity work.sqrt_control
        port map (
            clk     => clk,
            reset   => reset,
            start   => start,
            last    => last_s,
            sel_d   => sel_d_s,
            ld_d    => ld_d_s,
            init_dp => init_dp_s,
            ld_r    => ld_r_s,
            ld_z    => ld_z_s,
            ld_j    => ld_j_s,
            done    => done
        );

    -- Johnson counter with no binary arithmetic.
    -- The same init_dp_s initializes R, Z, and the counter during WAIT.
    -- The top does not use j_state.
    u_johnson : entity work.johnson_control
        generic map (
            n => n
        )
        port map (
            clk     => clk,
            init    => init_dp_s,
            ld      => ld_j_s,
            last    => last_s,
            j_state => open
        );

    -- Datapath: D, S=NOT(R), Z, W and LOW2N logic, and one add_sub.
    u_datapath : entity work.sqrt_datapath_c1_v2
        generic map (
            n => n
        )
        port map (
            clk     => clk,
            a       => A,
            sel_d   => sel_d_s,
            ld_d    => ld_d_s,
            init_dp => init_dp_s,
            ld_r    => ld_r_s,
            ld_z    => ld_z_s,
            result  => result
        );
end architecture structural;
