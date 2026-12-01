library ieee;
use ieee.std_logic_1164.all;

-- Avalon-MM slave peripheral (sqrt_avalon).
-- Adapts sqrt_struct_c1_v2 (n = 16, 32 bits -> 16 bits) to an Avalon-MM slave
-- connected to the Nios II data_master, without PIO ports.
--
-- Register map (32-bit words, readLatency = 0):
--   offset 0 (write): stores operand A (32 bits), clears done_reg and issues
--                     a one-cycle start pulse.
--   offset 0 (read) : stored result (16 bits zero-extended to 32 bits).
--   offset 1 (read) : status (bit 0 = done_reg).
entity sqrt_avalon_wrapper is
    port (
        clk        : in  std_logic;
        reset      : in  std_logic;
        chipselect : in  std_logic;
        address    : in  std_logic_vector(0 downto 0);
        write      : in  std_logic;
        writedata  : in  std_logic_vector(31 downto 0);
        read       : in  std_logic;
        readdata   : out std_logic_vector(31 downto 0)
    );
end entity sqrt_avalon_wrapper;

architecture rtl of sqrt_avalon_wrapper is
    signal reg_a       : std_logic_vector(31 downto 0) := (others => '0');
    signal res_reg     : std_logic_vector(15 downto 0) := (others => '0');
    signal start_pulse : std_logic := '0';
    signal done_reg    : std_logic := '0';

    signal res16_s     : std_logic_vector(15 downto 0);
    signal done_s      : std_logic;
begin
    u_sqrt : entity work.sqrt_struct_c1_v2
        generic map (
            n => 16
        )
        port map (
            clk    => clk,
            reset  => reset,
            start  => start_pulse,
            A      => reg_a,
            result => res16_s,
            done   => done_s
        );

    p_avalon : process(clk, reset)
    begin
        if reset = '1' then
            reg_a       <= (others => '0');
            res_reg     <= (others => '0');
            start_pulse <= '0';
            done_reg    <= '0';
        elsif rising_edge(clk) then
            start_pulse <= '0';

            if (chipselect = '1') and (write = '1') and (address = "0") then
                reg_a       <= writedata;
                start_pulse <= '1';
                done_reg    <= '0';
            end if;

            if done_s = '1' then
                res_reg  <= res16_s;
                done_reg <= '1';
            end if;
        end if;
    end process p_avalon;

    readdata <= (31 downto 16 => '0') & res_reg when address = "0" else
                (31 downto 1  => '0') & done_reg;
end architecture rtl;
