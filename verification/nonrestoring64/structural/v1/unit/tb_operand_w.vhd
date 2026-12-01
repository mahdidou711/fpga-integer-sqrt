library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- COMPONENTS: all values of Z (8 bits) and q (2 bits).
entity tb_operand_w is
end entity tb_operand_w;

architecture sim of tb_operand_w is
    constant N : positive := 8;
    signal z : std_logic_vector(N-1 downto 0) := (others => '0');
    signal q : std_logic_vector(1 downto 0) := "00";
    signal w : std_logic_vector(N-1 downto 0);
begin
    dut : entity work.operand_w
        generic map (n => N)
        port map (z => z, q => q, w => w);

    stim : process
        variable zv : std_logic_vector(N-1 downto 0);
        variable qv : std_logic_vector(1 downto 0);
        variable expected : std_logic_vector(N-1 downto 0);
        variable c : integer;
        variable base : integer;
    begin
        for zi in 0 to (2**N)-1 loop
            for qi in 0 to 3 loop
                zv := std_logic_vector(to_unsigned(zi, N));
                qv := std_logic_vector(to_unsigned(qi, 2));
                z <= zv;
                q <= qv;
                -- Arithmetic Oracle independent of the XOR doors of the DUT.
                if qi = 0 then c := 0; else c := 1; end if;
                if (zi mod 2) = 0 then
                    base := zi;
                else
                    base := (2**N - 1) - zi;
                end if;
                expected := std_logic_vector(to_unsigned((base + c) mod (2**N), N));
                wait for 1 ns;
                assert w = expected
                    report "OPERAND_W FAIL Z=" & integer'image(zi) &
                           " q=" & integer'image(qi)
                    severity failure;
            end loop;
        end loop;
        report "TB_OPERAND_W PASS - 1024 of 1024, n=8" severity note;
        wait;
    end process stim;
end architecture sim;
