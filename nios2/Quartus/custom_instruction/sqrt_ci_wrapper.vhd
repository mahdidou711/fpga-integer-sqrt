library ieee;
use ieee.std_logic_1164.all;

-- Multi-cycle Nios II custom instruction wrapper.
-- Adapts sqrt_struct_c1_v2 (n = 16, 32 bits -> 16 bits) to the variable-length
-- Nios II custom instruction slave interface (start / done).
entity sqrt_ci_wrapper is
    port (
        clk    : in  std_logic;
        clk_en : in  std_logic;
        reset  : in  std_logic;
        start  : in  std_logic;
        dataa  : in  std_logic_vector(31 downto 0);
        done   : out std_logic;
        result : out std_logic_vector(31 downto 0)
    );
end entity sqrt_ci_wrapper;

architecture structural of sqrt_ci_wrapper is
    signal start_i : std_logic;
    signal res16_s : std_logic_vector(15 downto 0);
begin
    start_i <= start and clk_en;

    u_sqrt : entity work.sqrt_struct_c1_v2
        generic map (
            n => 16
        )
        port map (
            clk    => clk,
            reset  => reset,
            start  => start_i,
            A      => dataa,
            result => res16_s,
            done   => done
        );

    result <= (31 downto 16 => '0') & res16_s;
end architecture structural;
