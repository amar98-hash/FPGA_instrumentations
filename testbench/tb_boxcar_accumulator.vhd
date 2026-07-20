-- ============================================================================
-- File: tb_boxcar_accumulator.vhd
--
-- Self-checking VHDL-2008 testbench for boxcar_accumulator.vhd
--
-- Tests:
--   1. Window size = 1
--   2. Arbitrary window size = 3
--   3. Arbitrary window size = 5
--   4. Negative and mixed signed samples
--   5. sample_valid_i gaps
--   6. Runtime window-size reconfiguration
--
-- The DUT outputs the moving sum only. No division is checked here.
-- ============================================================================

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;

library work;
use work.boxcar_accumulator_pkg.all;

entity tb_boxcar_accumulator is
end entity tb_boxcar_accumulator;

architecture sim of tb_boxcar_accumulator is

    constant CLK_PERIOD_C : time := 8 ns;

    constant DATA_WIDTH_C      : positive := 14;
    constant MAX_WINDOW_SIZE_C : positive := 16;

    constant WINDOW_WIDTH_C : positive :=
        clog2(MAX_WINDOW_SIZE_C + 1);

    constant SUM_WIDTH_C : positive :=
        DATA_WIDTH_C + clog2(MAX_WINDOW_SIZE_C);

    signal clk_i   : std_logic := '0';
    signal rst_n_i : std_logic := '0';

    signal sample_valid_i : std_logic := '0';
    signal sample_i       : signed(DATA_WIDTH_C - 1 downto 0) :=
        (others => '0');

    signal window_size_i : unsigned(WINDOW_WIDTH_C - 1 downto 0) :=
        (others => '0');

    signal configuration_load_i : std_logic := '0';

    signal sum_valid_o : std_logic;

    signal window_sum_o : signed(SUM_WIDTH_C - 1 downto 0);

    signal simulation_done : boolean := false;

begin

    ---------------------------------------------------------------------------
    -- Clock generation
    ---------------------------------------------------------------------------

    clk_i <= not clk_i after CLK_PERIOD_C / 2
        when not simulation_done
        else '0';

    ---------------------------------------------------------------------------
    -- Device under test
    ---------------------------------------------------------------------------

    dut : entity work.boxcar_accumulator
        generic map (
            DATA_WIDTH      => DATA_WIDTH_C,
            MAX_WINDOW_SIZE => MAX_WINDOW_SIZE_C
        )
        port map (
            clk_i                => clk_i,
            rst_n_i              => rst_n_i,

            sample_valid_i       => sample_valid_i,
            sample_i             => sample_i,

            window_size_i        => window_size_i,
            configuration_load_i => configuration_load_i,

            sum_valid_o          => sum_valid_o,
            window_sum_o         => window_sum_o
        );

    ---------------------------------------------------------------------------
    -- Stimulus and self-checking reference model
    ---------------------------------------------------------------------------

    stimulus_proc : process

        type reference_memory_t is array (
            0 to MAX_WINDOW_SIZE_C - 1
        ) of integer;

        variable reference_memory_v : reference_memory_t :=
            (others => 0);

        variable reference_pointer_v : natural range
            0 to MAX_WINDOW_SIZE_C - 1 := 0;

        variable reference_fill_v : natural range
            0 to MAX_WINDOW_SIZE_C := 0;

        variable reference_window_v : natural range
            1 to MAX_WINDOW_SIZE_C := 1;

        variable reference_sum_v : integer := 0;

        variable accepted_samples_v : natural := 0;

        -----------------------------------------------------------------------
        -- Reset DUT and reference model
        -----------------------------------------------------------------------

        procedure reset_dut is
        begin
            sample_valid_i       <= '0';
            sample_i             <= (others => '0');
            configuration_load_i <= '0';
            window_size_i        <= (others => '0');
            rst_n_i              <= '0';

            reference_memory_v  := (others => 0);
            reference_pointer_v := 0;
            reference_fill_v    := 0;
            reference_window_v  := 1;
            reference_sum_v     := 0;
            accepted_samples_v  := 0;

            wait for 4 * CLK_PERIOD_C;
            wait until falling_edge(clk_i);

            rst_n_i <= '1';

            wait until rising_edge(clk_i);
            wait for 1 ns;

            assert sum_valid_o = '0'
                report "sum_valid_o should be low immediately after reset"
                severity error;

            assert to_integer(window_sum_o) = 0
                report "window_sum_o should be zero after reset"
                severity error;
        end procedure reset_dut;

        -----------------------------------------------------------------------
        -- Configure a new window size
        -----------------------------------------------------------------------

        procedure configure_window(
            constant requested_window : in positive
        ) is
        begin
            assert requested_window <= MAX_WINDOW_SIZE_C
                report "Testbench requested a window larger than MAX_WINDOW_SIZE"
                severity failure;

            wait until falling_edge(clk_i);

            window_size_i <= to_unsigned(
                requested_window,
                window_size_i'length
            );

            configuration_load_i <= '1';
            sample_valid_i       <= '0';

            wait until rising_edge(clk_i);
            wait for 1 ns;

            configuration_load_i <= '0';

            reference_memory_v  := (others => 0);
            reference_pointer_v := 0;
            reference_fill_v    := 0;
            reference_window_v  := requested_window;
            reference_sum_v     := 0;
            accepted_samples_v  := 0;

            assert sum_valid_o = '0'
                report "sum_valid_o asserted during configuration load"
                severity error;

            assert to_integer(window_sum_o) = 0
                report "window_sum_o was not cleared by configuration load"
                severity error;
        end procedure configure_window;

        -----------------------------------------------------------------------
        -- Send an invalid cycle
        -----------------------------------------------------------------------

        procedure send_invalid_cycle is
        begin
            wait until falling_edge(clk_i);

            sample_valid_i       <= '0';
            configuration_load_i <= '0';
            sample_i             <= (others => '0');

            wait until rising_edge(clk_i);
            wait for 1 ns;

            assert sum_valid_o = '0'
                report "sum_valid_o asserted during an invalid input cycle"
                severity error;
        end procedure send_invalid_cycle;

        -----------------------------------------------------------------------
        -- Send one valid sample and compare against reference model
        -----------------------------------------------------------------------

        procedure send_sample(
            constant sample_value : in integer
        ) is
            variable oldest_sample_v : integer;
        begin
            assert sample_value >= -(2 ** (DATA_WIDTH_C - 1))
                and sample_value <= (2 ** (DATA_WIDTH_C - 1)) - 1
                report "Input sample does not fit DATA_WIDTH"
                severity failure;

            wait until falling_edge(clk_i);

            sample_i <= to_signed(
                sample_value,
                sample_i'length
            );

            sample_valid_i       <= '1';
            configuration_load_i <= '0';

            wait until rising_edge(clk_i);
            wait for 1 ns;

            sample_valid_i <= '0';

            accepted_samples_v := accepted_samples_v + 1;

            if reference_fill_v < reference_window_v then

                ---------------------------------------------------------------
                -- Initial fill phase
                ---------------------------------------------------------------

                reference_memory_v(reference_pointer_v) :=
                    sample_value;

                reference_sum_v :=
                    reference_sum_v + sample_value;

                reference_fill_v :=
                    reference_fill_v + 1;

            else

                ---------------------------------------------------------------
                -- Steady-state moving-window phase
                ---------------------------------------------------------------

                oldest_sample_v :=
                    reference_memory_v(reference_pointer_v);

                reference_memory_v(reference_pointer_v) :=
                    sample_value;

                reference_sum_v :=
                    reference_sum_v
                    + sample_value
                    - oldest_sample_v;

            end if;

            -------------------------------------------------------------------
            -- Advance reference circular pointer
            -------------------------------------------------------------------

            if reference_pointer_v = reference_window_v - 1 then
                reference_pointer_v := 0;
            else
                reference_pointer_v := reference_pointer_v + 1;
            end if;

            -------------------------------------------------------------------
            -- Check output validity and value
            -------------------------------------------------------------------

            if reference_fill_v = reference_window_v then

                assert sum_valid_o = '1'
                    report
                        "Missing sum_valid_o at accepted sample "
                        & integer'image(accepted_samples_v)
                        & ", window size "
                        & integer'image(reference_window_v)
                    severity error;

                assert to_integer(window_sum_o) = reference_sum_v
                    report
                        "Window sum mismatch at accepted sample "
                        & integer'image(accepted_samples_v)
                        & ", window size "
                        & integer'image(reference_window_v)
                        & ". Expected "
                        & integer'image(reference_sum_v)
                        & ", received "
                        & integer'image(to_integer(window_sum_o))
                    severity error;

            else

                assert sum_valid_o = '0'
                    report
                        "sum_valid_o asserted before the window was full at "
                        & "accepted sample "
                        & integer'image(accepted_samples_v)
                    severity error;

            end if;
        end procedure send_sample;

    begin

        report "Starting boxcar accumulator testbench"
            severity note;

        -----------------------------------------------------------------------
        -- Test 1: window size = 1
        --
        -- Every valid output should equal the current input sample.
        -----------------------------------------------------------------------

        report "Test 1: window size 1"
            severity note;

        reset_dut;
        configure_window(1);

        send_sample(10);
        send_sample(-20);
        send_sample(300);
        send_sample(-400);

        -----------------------------------------------------------------------
        -- Test 2: arbitrary window size = 3
        -----------------------------------------------------------------------

        report "Test 2: window size 3"
            severity note;

        configure_window(3);

        send_sample(1);   -- no valid sum yet
        send_sample(2);   -- no valid sum yet
        send_sample(3);   -- sum = 6
        send_sample(4);   -- sum = 9
        send_sample(5);   -- sum = 12
        send_sample(6);   -- sum = 15

        -----------------------------------------------------------------------
        -- Test 3: arbitrary window size = 5
        -----------------------------------------------------------------------

        report "Test 3: window size 5"
            severity note;

        configure_window(5);

        send_sample(10);
        send_sample(20);
        send_sample(30);
        send_sample(40);
        send_sample(50);  -- sum = 150
        send_sample(60);  -- sum = 200
        send_sample(70);  -- sum = 250

        -----------------------------------------------------------------------
        -- Test 4: negative and mixed signed values
        -----------------------------------------------------------------------

        report "Test 4: signed negative and mixed values"
            severity note;

        configure_window(4);

        send_sample(-10);
        send_sample(-20);
        send_sample(-30);
        send_sample(-40); -- sum = -100
        send_sample(50);  -- sum = -40
        send_sample(60);  -- sum = 40
        send_sample(-70); -- sum = 0
        send_sample(80);  -- sum = 120

        -----------------------------------------------------------------------
        -- Test 5: sample-valid gaps
        --
        -- Invalid cycles must not change the sum, fill count, or pointer.
        -----------------------------------------------------------------------

        report "Test 5: valid gaps"
            severity note;

        configure_window(3);

        send_sample(5);
        send_invalid_cycle;
        send_invalid_cycle;

        send_sample(10);
        send_invalid_cycle;

        send_sample(15);  -- sum = 30
        send_invalid_cycle;

        send_sample(20);  -- sum = 45
        send_invalid_cycle;
        send_invalid_cycle;

        send_sample(25);  -- sum = 60

        -----------------------------------------------------------------------
        -- Test 6: runtime reconfiguration
        --
        -- Changing the window must clear the old state and begin a fresh fill.
        -----------------------------------------------------------------------

        report "Test 6: runtime reconfiguration"
            severity note;

        configure_window(4);

        send_sample(100);
        send_sample(200);
        send_sample(300);
        send_sample(400); -- sum = 1000
        send_sample(500); -- sum = 1400

        configure_window(2);

        send_sample(7);   -- no valid sum yet
        send_sample(8);   -- sum = 15
        send_sample(9);   -- sum = 17
        send_sample(10);  -- sum = 19

        configure_window(6);

        send_sample(1);
        send_sample(2);
        send_sample(3);
        send_sample(4);
        send_sample(5);
        send_sample(6);   -- sum = 21
        send_sample(7);   -- sum = 27

        -----------------------------------------------------------------------
        -- Finish
        -----------------------------------------------------------------------

        sample_valid_i       <= '0';
        configuration_load_i <= '0';
        sample_i             <= (others => '0');

        wait for 3 * CLK_PERIOD_C;

        report "All boxcar accumulator tests completed successfully"
            severity note;

        simulation_done <= true;

        wait for CLK_PERIOD_C;
        finish;

    end process stimulus_proc;

end architecture sim;