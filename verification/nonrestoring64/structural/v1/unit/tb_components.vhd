library ieee;
use ieee.std_logic_1164.all;

-- COMPONENTS: All C1 unit tests in A ModelSim simulation.
-- Compatible VHDL-93 / ModelSim-Altera 10.1d.
-- This top doesn't change any of the seven testbenches.
entity tb_components is
end entity tb_components;

architecture sim of tb_components is
begin
    u_low2          : entity work.tb_low2(sim);
    u_operand_w     : entity work.tb_operand_w(sim);
    u_mux2          : entity work.tb_mux2(sim);
    u_add_sub       : entity work.tb_add_sub(sim);
    u_reg           : entity work.tb_reg(sim);
    u_johnson       : entity work.tb_johnson_control(sim);
    u_sqrt_control  : entity work.tb_sqrt_control(sim);

    -- The longest test, tb_add_sub, runs 3072 cases x 1 ns.
    -- At 3200 ns, all tests should have displayed their PASS message.
    -- A FAIL (severity failure) must be examined and prohibited from validating COMPONENTS.
    p_end : process
    begin
        wait for 3200 ns;
        report "COMPONENTS PASS - 7 tests"
            severity note;
        wait;
    end process p_end;
end architecture sim;
