library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity sqrt16 is
    port (
        clk   : in  std_logic;
        reset : in  std_logic;                    -- Reset asynchronous active to '0'.
        start : in  std_logic;                    -- Request for calculation, accepted only in state IDLE.
        X_in  : in  std_logic_vector(15 downto 0);
        R_out : out std_logic_vector(7 downto 0); -- result
        done  : out std_logic                     -- purpose calculation
    );
end sqrt16;

architecture comportementale of sqrt16 is

    type state_t is (IDLE, COMPUTE, FINISH);
    signal state  : state_t;

    signal X_reg : unsigned(16 downto 0); -- 17 bits to avoid overflowing
    signal Z_reg : unsigned(16 downto 0);
    signal V_reg : unsigned(16 downto 0);
    signal cpt   : integer range 0 to 7;

begin

    process(clk, reset)
        variable Z_tmp : unsigned(16 downto 0); -- intermediate value Z+V
    begin
        if reset = '0' then
            state  <= IDLE;
            done  <= '0';
            R_out <= (others => '0');
            X_reg <= (others => '0');
            Z_reg <= (others => '0');
            V_reg <= (others => '0');
            cpt   <= 0;

        elsif rising_edge(clk) then
            case state is

                when IDLE =>
                    done <= '0';
                    if start = '1' then
                        X_reg <= '0' & unsigned(X_in); -- Zero-extend the operand to 17 bits
                        V_reg <= to_unsigned(16384, 17); -- 2^14
                        Z_reg <= (others => '0');
                        cpt   <= 0;
                        state  <= COMPUTE;
                    end if;

                when COMPUTE =>
                    -- Step 1: Z_tmp = Z + V (local variable, no conflict)
                    Z_tmp := Z_reg + V_reg;

                    -- Step 2: Test X >= Z_tmp
                    if X_reg >= Z_tmp then
                        X_reg <= X_reg - Z_tmp;              -- X = X - Z
                        Z_reg <= shift_right(Z_tmp + V_reg, 1); -- Z = (Z+2V)/2
                    else
                        Z_reg <= shift_right(Z_tmp - V_reg, 1); -- Z = Z/2
                    end if;

                    -- Step 3: V = V/4
                    V_reg <= shift_right(V_reg, 2);

                    -- Increment the iteration counter.
                    if cpt = 7 then
                        state <= FINISH;
                    else
                        cpt <= cpt + 1;
                    end if;

                when FINISH =>
                    R_out <= std_logic_vector(Z_reg(7 downto 0));
                    done  <= '1';
                    state  <= IDLE;

            end case;
        end if;
    end process;

end comportementale;