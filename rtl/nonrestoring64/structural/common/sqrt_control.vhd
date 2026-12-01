library ieee;
use ieee.std_logic_1164.all;

-- Three-state Moore controller with explicit one-hot encoding.
-- The datapath computes D, R, and Z.
entity sqrt_control is
    port (
        clk      : in  std_logic;
        reset    : in  std_logic;  -- '1': asynchronous return to WAIT
        start    : in  std_logic;  -- demande acceptee uniquement en WAIT
        last     : in  std_logic;  -- from Johnson counter, before En
        sel_d    : out std_logic;  -- '1' : A ; '0' : D decale
        ld_d     : out std_logic;  -- loading register D
        init_dp  : out std_logic;  -- initializes R, Z and Johnson (asynchronous)
        ld_r     : out std_logic;  -- loading register R
        ld_z     : out std_logic;  -- loading register Z
        ld_j     : out std_logic;  -- No Johnson counter
        done     : out std_logic   -- Moore output, '1' in DONE
    );
end entity sqrt_control;

architecture rtl of sqrt_control is
    -- Encoding: bit 0 = WAIT, bit 1 = COMPUTE, bit 2 = DONE.
    constant ST_WAIT    : std_logic_vector(2 downto 0) := "001";
    constant ST_COMPUTE : std_logic_vector(2 downto 0) := "010";
    constant ST_DONE    : std_logic_vector(2 downto 0) := "100";

    signal state_q : std_logic_vector(2 downto 0);
    signal state_d : std_logic_vector(2 downto 0);
begin
    -- State register with asynchronous reset and rising-edge updates.
    p_state : process(clk, reset)
    begin
        if reset = '1' then
            state_q <= ST_WAIT;
        elsif rising_edge(clk) then
            state_q <= state_d;
        end if;
    end process p_state;

    -- Next-state logic.
    p_next : process(state_q, start, last)
    begin
        -- Return to idle for an invalid state encoding.
        state_d <= ST_WAIT;
        case state_q is
            when ST_WAIT =>
                if start = '1' then
                    state_d <= ST_COMPUTE;
                else
                    state_d <= ST_WAIT;
                end if;

            when ST_COMPUTE =>
                if last = '1' then
                    state_d <= ST_DONE;
                else
                    state_d <= ST_COMPUTE;
                end if;

            when ST_DONE =>
                if start = '0' then
                    state_d <= ST_WAIT;
                else
                    state_d <= ST_DONE;
                end if;

            when others =>
                state_d <= ST_WAIT;
        end case;
    end process p_next;

    -- Moore outputs come from the state register bits.
    -- The WAIT bit directly drives datapath initialization.
    -- Check recovery and removal timing and actual encoding after synthesis.
    init_dp <= state_q(0);
    sel_d   <= state_q(0);
    ld_d    <= state_q(0) or state_q(1);
    ld_r    <= state_q(1);
    ld_z    <= state_q(1);
    ld_j    <= state_q(1);
    done    <= state_q(2);
end architecture rtl;
