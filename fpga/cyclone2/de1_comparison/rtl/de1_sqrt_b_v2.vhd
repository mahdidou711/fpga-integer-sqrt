library ieee;
use ieee.std_logic_1164.all;

-- Terasic DE1 top level of the structural V2 core (B V2), n = 32.
entity de1_sqrt_b_v2 is
    port (
        CLOCK_50 : in  std_logic;
        KEY      : in  std_logic_vector(1 downto 0);
        SW       : in  std_logic_vector(3 downto 0);
        HEX0     : out std_logic_vector(6 downto 0);
        HEX1     : out std_logic_vector(6 downto 0);
        HEX2     : out std_logic_vector(6 downto 0);
        HEX3     : out std_logic_vector(6 downto 0);
        LEDG     : out std_logic_vector(1 downto 0);
        LEDR     : out std_logic_vector(3 downto 0)
    );
end entity de1_sqrt_b_v2;

architecture structural of de1_sqrt_b_v2 is
    signal core_reset_s  : std_logic;
    signal core_start_s  : std_logic;
    signal core_a_s      : std_logic_vector(63 downto 0);
    signal core_result_s : std_logic_vector(31 downto 0);
    signal core_done_s   : std_logic;
begin
    u_harness : entity work.de1_sqrt_harness
        port map (
            CLOCK_50    => CLOCK_50,
            KEY         => KEY,
            SW          => SW,
            HEX0        => HEX0,
            HEX1        => HEX1,
            HEX2        => HEX2,
            HEX3        => HEX3,
            LEDG        => LEDG,
            LEDR        => LEDR,
            core_reset  => core_reset_s,
            core_start  => core_start_s,
            core_a      => core_a_s,
            core_result => core_result_s,
            core_done   => core_done_s
        );

    u_core : entity work.sqrt_struct_c1_v2
        generic map (
            n => 32
        )
        port map (
            clk    => CLOCK_50,
            reset  => core_reset_s,
            start  => core_start_s,
            A      => core_a_s,
            result => core_result_s,
            done   => core_done_s
        );
end architecture structural;
