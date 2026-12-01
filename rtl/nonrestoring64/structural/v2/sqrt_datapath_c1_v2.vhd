library ieee;
use ieee.std_logic_1164.all;

-- Structural datapath with separate D, R, and Z registers.
-- Even n >= 4. Operand A is 2*n bits and the result is n bits.
-- One add_sub instance in subtraction mode (Op = '1').
-- The top connects the FSM and the Johnson counter.
entity sqrt_datapath_c1_v2 is
    generic (
        n : positive := 32
    );
    port (
        clk     : in  std_logic;
        a       : in  std_logic_vector(2*n-1 downto 0);
        sel_d   : in  std_logic;  -- 1 : charger A ; 0 : decaler D de 2 bits
        ld_d    : in  std_logic;  -- enable synchrone de D
        init_dp : in  std_logic;  -- Asynchronous initialization of R and Z (WAIT)
        ld_r    : in  std_logic;  -- enable synchrone de R
        ld_z    : in  std_logic;  -- enable synchrone de Z
        result  : out std_logic_vector(n-1 downto 0)
    );
end entity sqrt_datapath_c1_v2;

architecture structural of sqrt_datapath_c1_v2 is
    signal d_q, d_next, d_shift : std_logic_vector(2*n-1 downto 0);
    signal s_q, s_next : std_logic_vector(n-1 downto 0);
    signal z_q, z_next : std_logic_vector(n-1 downto 0);
    signal q           : std_logic_vector(1 downto 0);
    signal l           : std_logic_vector(1 downto 0);
    signal w, g        : std_logic_vector(n-1 downto 0);
begin
    -- The width constraint ensures that all slices below are valid.
    check_generic : assert (n >= 4) and ((n mod 2) = 0)
        report "sqrt_datapath_c1_v2 : n must be even and at least 4"
        severity failure;

    -- Shifts are implemented as wiring.
    -- D supplies the next two operand bits during computation.
    d_shift <= d_q(2*n-3 downto 0) & "00";
    q <= d_q(2*n-1 downto 2*n-2);
    s_next <= g(n-3 downto 0) & l;
    z_next <= z_q(n-2 downto 0) & g(n-1);

    u_mux_d : entity work.mux2
        generic map (nb_bits => 2*n)
        port map (
            a   => a,
            b   => d_shift,
            sel => sel_d,
            y   => d_next
        );

    -- D captures A on a clock edge without asynchronous initialization.
    u_reg_d : entity work.reg
        generic map (nb_bits => 2*n)
        port map (
            Init       => '0',
            init_value => (others => '0'),
            ld         => ld_d,
            clk        => clk,
            E          => d_next,
            S          => d_q
        );

    -- LOW2N = complement of L = (-q) mod 4, without a subtractor.
    u_low2n : entity work.low2n_c1_v2
        port map (
            q => q,
            l => l
        );

    -- Form W using OR and XOR gates.
    u_operand_w : entity work.operand_w
        generic map (n => n)
        port map (
            z => z_q,
            q => q,
            w => w
        );

    -- The arithmetic instance computes G = S - W = NOT(H) mod 2^n. Cout is unused.
    -- Verify the number of arithmetic carry chains after synthesis.
    u_adder : entity work.add_sub
        generic map (nb_bits => n)
        port map (
            A    => s_q,
            B    => w,
            Op   => '1',
            S    => g,
            Cout => open
        );

    -- S = NOT(R) stores the remainder as an n-bit one's complement.
    -- Initialize S to zero because the initial R is -1.
    u_reg_r : entity work.reg
        generic map (nb_bits => n)
        port map (
            Init       => init_dp,
            init_value => (others => '0'),
            ld         => ld_r,
            clk        => clk,
            E          => s_next,
            S          => s_q
        );

    -- In DONE, ld_z=0 holds the result in Z.
    -- Returning to WAIT asserts init_dp and clears Z.
    u_reg_z : entity work.reg
        generic map (nb_bits => n)
        port map (
            Init       => init_dp,
            init_value => (others => '0'),
            ld         => ld_z,
            clk        => clk,
            E          => z_next,
            S          => z_q
        );

    result <= z_q;
end architecture structural;
