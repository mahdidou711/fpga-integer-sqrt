library ieee;
use ieee.std_logic_1164.all;

-- Generic Johnson counter: n iterations for even n >= 4.
-- The counter uses shifts and feedback.
-- The external reg entity holds the state.
entity johnson_control is
    generic (
        n : positive := 32
    );
    port (
        clk     : in  std_logic;
        init    : in  std_logic;  -- '1': zero asynchronous initialization
        ld      : in  std_logic;  -- '1': a step to the rising front
        last    : out std_logic;  -- '1' before the last iteration
        j_state : out std_logic_vector(n/2-1 downto 0)
    );
end entity johnson_control;

architecture structural of johnson_control is
    constant m : natural := n / 2;
    signal j_q    : std_logic_vector(m-1 downto 0);
    signal j_next : std_logic_vector(m-1 downto 0);
begin
    -- Even n >= 4 ensures m >= 2.
    -- The static 'n mod 2' expression requires no hardware adder.
    check_generic : assert (n >= 4) and ((n mod 2) = 0)
        report "johnson_control : n must be even and at least 4"
        severity failure;

    -- Shift with the inverted most significant bit fed back.
    j_next <= j_q(m-2 downto 0) & (not j_q(m-1));

    -- Last state of the sequence: 10...0.
    -- Observe during COMPUTE before the final computation edge.
    last <= j_q(m-1) and (not j_q(m-2));

    -- Expose the state for debugging and alternate datapaths.
    j_state <= j_q;

    u_j_reg : entity work.reg
        generic map (
            nb_bits => m
        )
        port map (
            Init       => init,
            init_value => (others => '0'),
            ld         => ld,
            clk        => clk,
            E          => j_next,
            S          => j_q
        );
end architecture structural;
