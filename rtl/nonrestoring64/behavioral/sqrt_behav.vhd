library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sqrt_behav is
    generic (
			n : positive range 1 to 32 := 32
	);
    port (
        clk    : in  std_logic;
        reset  : in  std_logic;
        start  : in  std_logic;
        A      : in  std_logic_vector(2*n-1 downto 0);
        result : out std_logic_vector(n-1 downto 0);
        done   : out std_logic
    );
end entity sqrt_behav;


architecture rtl of sqrt_behav is

    --------------------------------------------------------------------
    -- At n = 32, the counter runs from 0 through 31.
    --------------------------------------------------------------------
    constant COUNT_WIDTH : positive := 5;

    --------------------------------------------------------------------
    -- FSM encoding
    -- Initialization takes place directly in WAIT.
    --------------------------------------------------------------------
    constant STATE_WAIT    : std_logic_vector(1 downto 0) := "00";
    constant STATE_COMPUTE : std_logic_vector(1 downto 0) := "10";
    constant STATE_DONE    : std_logic_vector(1 downto 0) := "11";

    --------------------------------------------------------------------
    -- State and datapath registers
    --------------------------------------------------------------------
    signal state_reg : std_logic_vector(1 downto 0);

    signal d_reg : std_logic_vector(2*n-1 downto 0);
    signal r_reg : std_logic_vector(n+1 downto 0);
    signal z_reg : std_logic_vector(n-1 downto 0);

    signal count_reg : std_logic_vector(COUNT_WIDTH-1 downto 0);

begin

    --------------------------------------------------------------------
    -- Z holds the partial or final root.
    -- The output is valid when done = '1'.
    --------------------------------------------------------------------
    result <= z_reg;


    --------------------------------------------------------------------
    -- Single process for the FSM and datapath
    --------------------------------------------------------------------
    process(clk, reset)

        ----------------------------------------------------------------
        -- Intermediate arithmetic uses n+2 bits (34 at n = 32).
        --
        ----------------------------------------------------------------
        variable r_ext  : signed(n+1 downto 0);
        variable z_ext  : signed(n+1 downto 0);
        variable q_ext  : signed(n+1 downto 0);
        variable r_next : signed(n+1 downto 0);

        variable z_next : std_logic_vector(n-1 downto 0);

    begin

        ----------------------------------------------------------------
        -- Asynchronous active-high reset
        ----------------------------------------------------------------
        if reset = '1' then

				 state_reg <= STATE_WAIT;
				 done      <= '0';


        elsif rising_edge(clk) then

            case state_reg is

                --------------------------------------------------------
                -- WAIT
                --------------------------------------------------------
                when STATE_WAIT =>

                    done <= '0';

                    if start = '1' then

                        d_reg     <= A;
                        r_reg     <= (others => '0');
                        z_reg     <= (others => '0');
                        count_reg <= (others => '0');

                        state_reg <= STATE_COMPUTE;

                    else

                        state_reg <= STATE_WAIT;

                    end if;


                --------------------------------------------------------
                -- COMPUTE
                -- One complete iteration per cycle
                --------------------------------------------------------
                when STATE_COMPUTE =>

                    ----------------------------------------------------
                    -- R already has n+2 bits.
                    ----------------------------------------------------
                    r_ext := signed(r_reg);

                    ----------------------------------------------------
                    -- Z is unsigned.
                    -- Zero-extend before converting to signed.
                    ----------------------------------------------------
                    z_ext := resize(
                        signed('0' & z_reg),
                        z_ext'length
                    );

                    ----------------------------------------------------
                    -- q contains the two most significant bits of D.
                    ----------------------------------------------------
                    q_ext := resize(
                        signed('0' & d_reg(2*n-1 downto 2*n-2)),
                        q_ext'length
                    );


                    ----------------------------------------------------
                    -- Update the remainder
                    --
                    -- If the previous R is non-negative:
                    -- Rnew = 4R + q - (4Z + 1)
                    --
                    -- Otherwise:
                    -- Rnew = 4R + q + (4Z + 3)
                    ----------------------------------------------------
                    if r_reg(n+1) = '0' then

                        r_next :=
                            shift_left(r_ext, 2)
                            + q_ext
                            - (
                                shift_left(z_ext, 2)
                                + to_signed(1, r_next'length)
                              );

                    else

                        r_next :=
                            shift_left(r_ext, 2)
                            + q_ext
                            + (
                                shift_left(z_ext, 2)
                                + to_signed(3, r_next'length)
                              );

                    end if;


                    ----------------------------------------------------
                    -- Store the new remainder
                    ----------------------------------------------------
                    r_reg <= std_logic_vector(r_next);


                    ----------------------------------------------------
                    -- Update Z from the sign of the new remainder
                    ----------------------------------------------------
                    z_next := std_logic_vector(
                        shift_left(unsigned(z_reg), 1)
                    );

                    if r_next(r_next'high) = '0' then
                        z_next(0) := '1';
                    else
                        z_next(0) := '0';
                    end if;

                    z_reg <= z_next;


                    ----------------------------------------------------
                    -- D <- 4D
                    ----------------------------------------------------
                    d_reg <= std_logic_vector(
                        shift_left(unsigned(d_reg), 2)
                    );


                    ----------------------------------------------------
                    -- Count iterations and finish after n
                    ----------------------------------------------------
                    if unsigned(count_reg) =
                       to_unsigned(n-1, count_reg'length) then

                        done      <= '1';
                        state_reg <= STATE_DONE;

                    else

                        done <= '0';

                        count_reg <= std_logic_vector(
                            unsigned(count_reg) + 1
                        );

                        state_reg <= STATE_COMPUTE;

                    end if;


                --------------------------------------------------------
                -- DONE
                --------------------------------------------------------
                when STATE_DONE =>

                    done <= '1';

                    -- Wait for acknowledgment with start = 0
                    if start = '0' then
                        state_reg <= STATE_WAIT;
                    else
                        state_reg <= STATE_DONE;
                    end if;


                --------------------------------------------------------
                -- Recover from an invalid state
                --------------------------------------------------------
                when others =>

                    state_reg <= STATE_WAIT;

                    d_reg     <= (others => '0');
                    r_reg     <= (others => '0');
                    z_reg     <= (others => '0');
                    count_reg <= (others => '0');

                    done <= '0';

            end case;

        end if;

    end process;

end architecture rtl;