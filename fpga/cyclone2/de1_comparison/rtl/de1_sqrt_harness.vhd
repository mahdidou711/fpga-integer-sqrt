library ieee;
use ieee.std_logic_1164.all;

-- Terasic DE1 control and display logic shared by the behavioral (A V4) and
-- structural (B V2) 64-bit cores. The top level instantiates the core; this
-- block drives its reset, start and operand, then latches and displays the
-- result.
--
-- KEY(0)    : reset (active low on the board)
-- KEY(1)    : start (active low on the board)
-- SW(2..0)  : test vector selection; set it before pressing KEY(1)
-- SW(3)     : '0' shows result(15..0), '1' shows result(31..16)
-- LEDG(0)   : result latched and valid
-- LEDG(1)   : core done output
entity de1_sqrt_harness is
    port (
        CLOCK_50    : in  std_logic;
        KEY         : in  std_logic_vector(1 downto 0);
        SW          : in  std_logic_vector(3 downto 0);
        HEX0        : out std_logic_vector(6 downto 0);
        HEX1        : out std_logic_vector(6 downto 0);
        HEX2        : out std_logic_vector(6 downto 0);
        HEX3        : out std_logic_vector(6 downto 0);
        LEDG        : out std_logic_vector(1 downto 0);
        LEDR        : out std_logic_vector(3 downto 0);

        -- Interface to the square-root core (n = 32)
        core_reset  : out std_logic;
        core_start  : out std_logic;
        core_a      : out std_logic_vector(63 downto 0);
        core_result : in  std_logic_vector(31 downto 0);
        core_done   : in  std_logic
    );
end entity de1_sqrt_harness;

architecture rtl of de1_sqrt_harness is
    signal reset_i        : std_logic;
    signal start_raw      : std_logic;
    signal start_meta     : std_logic;  -- first synchroniser flip-flop
    signal start_sync     : std_logic;  -- second flip-flop: start seen by the core
    signal start_prev     : std_logic;  -- rising-edge detection
    signal result_latched : std_logic_vector(31 downto 0);
    signal valid_reg      : std_logic;
    signal half_word      : std_logic_vector(15 downto 0);
begin
    -- DE1 push buttons read '0' while pressed.
    reset_i   <= not KEY(0);
    start_raw <= not KEY(1);

    p_start_sync : process(CLOCK_50, reset_i)
    begin
        if reset_i = '1' then
            start_meta <= '0';
            start_sync <= '0';
            start_prev <= '0';
        elsif rising_edge(CLOCK_50) then
            start_meta <= start_raw;
            start_sync <= start_meta;
            start_prev <= start_sync;
        end if;
    end process p_start_sync;

    -- ROM of the 8 test operands (expected integer root in the comment).
    with SW(2 downto 0) select
        core_a <= x"0000000000000000" when "000",  -- 0x00000000
                  x"000000000000000F" when "001",  -- 0x00000003
                  x"0000000000000200" when "010",  -- 0x00000016
                  x"0000000047386231" when "011",  -- 0x00008707
                  x"00000000FFFFFFFF" when "100",  -- 0x0000FFFF
                  x"0123456789ABCDEF" when "101",  -- 0x11111111
                  x"FFFFFFFE00000000" when "110",  -- 0xFFFFFFFE
                  x"FFFFFFFFFFFFFFFF" when "111",  -- 0xFFFFFFFF
                  x"0000000000000000" when others;

    -- Same capture for both cores: B V2 clears result when it returns to WAIT.
    -- The valid_reg = '0' condition freezes the value on the first done cycle,
    -- before that return.
    p_capture : process(CLOCK_50, reset_i)
    begin
        if reset_i = '1' then
            result_latched <= (others => '0');
            valid_reg      <= '0';
        elsif rising_edge(CLOCK_50) then
            if start_sync = '1' and start_prev = '0' then
                result_latched <= (others => '0');
                valid_reg      <= '0';
            elsif core_done = '1' and valid_reg = '0' then
                result_latched <= core_result;
                valid_reg      <= '1';
            end if;
        end if;
    end process p_capture;

    half_word <= result_latched(31 downto 16) when SW(3) = '1'
                 else result_latched(15 downto 0);

    u_hex0 : entity work.hex_to_7seg
        port map (nibble => half_word(3 downto 0), seg => HEX0);
    u_hex1 : entity work.hex_to_7seg
        port map (nibble => half_word(7 downto 4), seg => HEX1);
    u_hex2 : entity work.hex_to_7seg
        port map (nibble => half_word(11 downto 8), seg => HEX2);
    u_hex3 : entity work.hex_to_7seg
        port map (nibble => half_word(15 downto 12), seg => HEX3);

    LEDG(0) <= valid_reg;
    LEDG(1) <= core_done;
    LEDR    <= SW;

    core_reset <= reset_i;
    core_start <= start_sync;
end architecture rtl;
