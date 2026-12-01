library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Verify the external eight-bit adder/subtractor.
-- Exercise both Op=0 (addition) and Op=1 (subtraction).
entity tb_add_sub is
end entity tb_add_sub;

architecture sim of tb_add_sub is
    constant N : positive := 8;
    signal a, b, s : std_logic_vector(N-1 downto 0) := (others => '0');
    signal op, cout : std_logic := '0';
begin
    dut : entity work.add_sub
        generic map (nb_bits => N)
        port map (A => a, B => b, Op => op, S => s, Cout => cout);

    stim : process
        variable result9 : integer;
        variable expected_c : std_logic;
        variable cases : natural := 0;
    begin
        -- 256 values for A and 6 limit values for B.
        for ai in 0 to 255 loop
            for bi in 0 to 5 loop
                case bi is
                    when 0 => b <= x"00";
                    when 1 => b <= x"01";
                    when 2 => b <= x"7F";
                    when 3 => b <= x"80";
                    when 4 => b <= x"FE";
                    when others => b <= x"FF";
                end case;
                a <= std_logic_vector(to_unsigned(ai, N));
                for oi in 0 to 1 loop
                    if oi = 0 then
                        op <= '0';
                        case bi is
                            when 0 => result9 := ai;
                            when 1 => result9 := ai + 1;
                            when 2 => result9 := ai + 127;
                            when 3 => result9 := ai + 128;
                            when 4 => result9 := ai + 254;
                            when others => result9 := ai + 255;
                        end case;
                    else
                        op <= '1';
                        case bi is
                            when 0 => result9 := ai;
                            when 1 => result9 := ai - 1;
                            when 2 => result9 := ai - 127;
                            when 3 => result9 := ai - 128;
                            when 4 => result9 := ai - 254;
                            when others => result9 := ai - 255;
                        end case;
                    end if;
                    result9 := result9 mod 512;
                    if result9 >= 256 then
                        expected_c := '1';
                    else
                        expected_c := '0';
                    end if;
                    wait for 1 ns;
                    assert s = std_logic_vector(to_unsigned(result9 mod 256, N))
                        report "ADD_SUB FAIL S A=" & integer'image(ai) &
                               " choix_B=" & integer'image(bi) &
                               " Op=" & integer'image(oi)
                        severity failure;
                    assert cout = expected_c
                        report "ADD_SUB FAIL Cout A=" & integer'image(ai) &
                               " choix_B=" & integer'image(bi) &
                               " Op=" & integer'image(oi)
                        severity failure;
                    cases := cases + 1;
                end loop;
            end loop;
        end loop;
        report "TB_ADD_SUB PASS - " & integer'image(cases) &
               " cases (8-bit addition and subtraction)" severity note;
        wait;
    end process stim;
end architecture sim;
