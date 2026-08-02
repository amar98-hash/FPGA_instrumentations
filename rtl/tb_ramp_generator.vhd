library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_ramp_generator is
end entity tb_ramp_generator;


architecture sim of tb_ramp_generator is

    constant CLK_PERIOD : time := 8 ns;  -- 125 MHz

    signal clk_i               : std_logic := '0';
    signal rstn_i              : std_logic := '0';
    signal enable_i            : std_logic := '0';

    signal vmax_i              : signed(13 downto 0) :=
                                 to_signed(8191, 14);

    signal period_i            : unsigned(31 downto 0) :=
                                 to_unsigned(16, 32);

    signal ramp_o              : signed(13 downto 0);
    signal ramp_start_window_o : std_logic;

begin

    ------------------------------------------------------------
    -- Clock generation
    ------------------------------------------------------------
    clk_i <= not clk_i after CLK_PERIOD / 2;


    ------------------------------------------------------------
    -- Device under test
    ------------------------------------------------------------
    dut : entity work.ramp_generator
        port map (
            clk_i               => clk_i,
            rstn_i              => rstn_i,
            enable_i            => enable_i,
            vmax_i              => vmax_i,
            period_i            => period_i,
            ramp_o              => ramp_o,
            ramp_start_window_o => ramp_start_window_o
        );


    ------------------------------------------------------------
    -- Test sequence
    ------------------------------------------------------------
    stimulus_proc : process
    begin

        --------------------------------------------------------
        -- Reset
        --------------------------------------------------------
        rstn_i   <= '0';
        enable_i <= '0';

        wait for 5 * CLK_PERIOD;

        rstn_i <= '1';

        wait for 2 * CLK_PERIOD;


        --------------------------------------------------------
        -- Enable full-range ramp
        --
        -- Expected ramp:
        -- -8192 to +8191 over 16 clock cycles
        --------------------------------------------------------
        enable_i <= '1';

        wait for 40 * CLK_PERIOD;


        --------------------------------------------------------
        -- Disable generator
        --
        -- ramp_o should return to -8192
        --------------------------------------------------------
        enable_i <= '0';

        wait for 5 * CLK_PERIOD;


        --------------------------------------------------------
        -- Test smaller positive maximum
        --------------------------------------------------------
        vmax_i   <= to_signed(4095, 14);
        period_i <= to_unsigned(8, 32);
        enable_i <= '1';

        wait for 24 * CLK_PERIOD;


        --------------------------------------------------------
        -- Test negative maximum
        --
        -- Ramp should go from -8192 to -2000
        --------------------------------------------------------
        enable_i <= '0';

        wait for 3 * CLK_PERIOD;

        vmax_i   <= to_signed(-2000, 14);
        period_i <= to_unsigned(10, 32);
        enable_i <= '1';

        wait for 30 * CLK_PERIOD;


        --------------------------------------------------------
        -- Finish simulation
        --------------------------------------------------------
        enable_i <= '0';

        wait for 5 * CLK_PERIOD;

        assert false
            report "Simulation completed successfully."
            severity failure;

    end process;

end architecture sim;