library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_adc_acquisition_top is
end entity tb_adc_acquisition_top;

architecture sim of tb_adc_acquisition_top is

    constant CLK_PERIOD  : time     := 8 ns;
    constant DATA_WIDTH  : positive := 14;
    constant ACC_WIDTH   : positive := 32;
    constant COUNT_WIDTH : positive := 16;

    signal clk            : std_logic := '0';
    signal rst_n          : std_logic := '0';
    signal sample_valid   : std_logic := '0';

    signal trigger_sample : signed(DATA_WIDTH - 1 downto 0) :=
                            (others => '0');

    signal accum_sample   : signed(DATA_WIDTH - 1 downto 0) :=
                            (others => '0');

    signal trigger_level  : signed(DATA_WIDTH - 1 downto 0) :=
                            (others => '0');

    signal hysteresis     : unsigned(DATA_WIDTH - 1 downto 0) :=
                            (others => '0');

    signal edge_sel       : std_logic := '0';
    signal enable         : std_logic := '0';

    signal delay_count    : unsigned(COUNT_WIDTH - 1 downto 0) :=
                            (others => '0');

    signal window_count   : unsigned(COUNT_WIDTH - 1 downto 0) :=
                            (others => '0');

    signal trigger        : std_logic;
    signal armed          : std_logic;
    signal window         : std_logic;
    signal busy           : std_logic;
    signal window_start   : std_logic;
    signal window_done    : std_logic;

    signal data           : signed(ACC_WIDTH - 1 downto 0);
    signal data_valid     : std_logic;

    signal acquisition_count : natural := 0;
    
constant ADC_CLK_HZ          : positive := 125_000_000;
constant TRIGGER_FREQ_HZ     : positive := 20;
constant TRIGGER_PERIOD      : positive := ADC_CLK_HZ / TRIGGER_FREQ_HZ;
constant TRIGGER_PULSE_WIDTH : positive := 4;

constant TRIGGER_LOW_VALUE   : integer := -100;
constant TRIGGER_HIGH_VALUE  : integer := 100;

constant ACCUM_MIN_VALUE     : integer := -1000;
constant ACCUM_MAX_VALUE     : integer := 1000;

begin

    clk <= not clk after CLK_PERIOD / 2;

    dut : entity work.adc_acquisition_top
        generic map (
            DATA_WIDTH  => DATA_WIDTH,
            ACC_WIDTH   => ACC_WIDTH,
            COUNT_WIDTH => COUNT_WIDTH
        )
        port map (
            clk_i            => clk,
            rst_n_i          => rst_n,
            sample_valid_i   => sample_valid,
            trigger_sample_i => trigger_sample,
            accum_sample_i   => accum_sample,
            trigger_level_i  => trigger_level,
            hysteresis_i     => hysteresis,
            edge_sel_i       => edge_sel,
            enable_i         => enable,
            delay_count_i    => delay_count,
            window_count_i   => window_count,
            trigger_o        => trigger,
            armed_o          => armed,
            window_o         => window,
            busy_o           => busy,
            window_start_o   => window_start,
            window_done_o    => window_done,
            data_o           => data,
            data_valid_o     => data_valid
        );
adc_emulator : process

    constant HALF_PERIOD : positive := TRIGGER_PERIOD / 2;
    constant ACCUM_RANGE : positive :=
        ACCUM_MAX_VALUE - ACCUM_MIN_VALUE;

    variable period_counter : natural range 0 to TRIGGER_PERIOD - 1 := 0;
    variable accum_value    : integer;

begin

    wait until falling_edge(clk);

    if rst_n = '0' then

        period_counter := 0;

        trigger_sample <= to_signed(
            TRIGGER_LOW_VALUE,
            DATA_WIDTH
        );

        accum_sample <= to_signed(
            ACCUM_MIN_VALUE,
            DATA_WIDTH
        );

    else

        if period_counter < TRIGGER_PULSE_WIDTH then

            trigger_sample <= to_signed(
                TRIGGER_HIGH_VALUE,
                DATA_WIDTH
            );

        else

            trigger_sample <= to_signed(
                TRIGGER_LOW_VALUE,
                DATA_WIDTH
            );

        end if;

        if period_counter < HALF_PERIOD then

            accum_value :=
                ACCUM_MIN_VALUE +
                (
                    ACCUM_RANGE *
                    integer(period_counter)
                ) /
                HALF_PERIOD;

        else

            accum_value :=
                ACCUM_MAX_VALUE -
                (
                    ACCUM_RANGE *
                    integer(period_counter - HALF_PERIOD)
                ) /
                (
                    TRIGGER_PERIOD - HALF_PERIOD
                );

        end if;

        accum_sample <= to_signed(
            accum_value,
            DATA_WIDTH
        );

        if period_counter = TRIGGER_PERIOD - 1 then
            period_counter := 0;
        else
            period_counter := period_counter + 1;
        end if;

    end if;

end process adc_emulator;

    scoreboard : process
        variable expected_sum   : signed(ACC_WIDTH - 1 downto 0) :=
                                  (others => '0');

        variable expected_data  : signed(ACC_WIDTH - 1 downto 0) :=
                                  (others => '0');

        variable previous_window : std_logic := '0';
    begin
        wait until rising_edge(clk);

        if rst_n = '0' then
            expected_sum    := (others => '0');
            expected_data   := (others => '0');
            previous_window := '0';
            acquisition_count <= 0;
        else
            if window = '1' then
                expected_sum :=
                    expected_sum + resize(accum_sample, ACC_WIDTH);

            elsif previous_window = '1' then
                expected_data := expected_sum;
                expected_sum  := (others => '0');

            else
                expected_sum := (others => '0');
            end if;

            previous_window := window;

            wait for 1 ps;

            if data_valid = '1' then
                assert data = expected_data
                    report "Accumulator result mismatch. Expected " &
                           integer'image(to_integer(expected_data)) &
                           ", received " &
                           integer'image(to_integer(data))
                    severity failure;

                acquisition_count <= acquisition_count + 1;
            end if;
        end if;
    end process scoreboard;

    pulse_checks : process
        variable previous_trigger      : std_logic := '0';
        variable previous_window_start : std_logic := '0';
        variable previous_window_done  : std_logic := '0';
        variable previous_data_valid   : std_logic := '0';
    begin
        wait until rising_edge(clk);
        wait for 1 ps;

        if rst_n = '0' then
            previous_trigger      := '0';
            previous_window_start := '0';
            previous_window_done  := '0';
            previous_data_valid   := '0';
        else
            assert not (
                trigger = '1' and previous_trigger = '1'
            )
                report "trigger_o remained high for more than one clock"
                severity failure;

            assert not (
                window_start = '1' and previous_window_start = '1'
            )
                report "window_start_o remained high for more than one clock"
                severity failure;

            assert not (
                window_done = '1' and previous_window_done = '1'
            )
                report "window_done_o remained high for more than one clock"
                severity failure;

            assert not (
                data_valid = '1' and previous_data_valid = '1'
            )
                report "data_valid_o remained high for more than one clock"
                severity failure;

            previous_trigger      := trigger;
            previous_window_start := window_start;
            previous_window_done  := window_done;
            previous_data_valid   := data_valid;
        end if;
    end process pulse_checks;

    stimulus : process

        procedure wait_clock_cycles (
            constant cycles : positive
        ) is
        begin
            for i in 1 to cycles loop
                wait until rising_edge(clk);
            end loop;
        end procedure wait_clock_cycles;

        procedure wait_for_acquisition (
            constant target_count : natural
        ) is
        begin
            loop
                wait until rising_edge(clk);
                wait for 1 ps;

                exit when acquisition_count >= target_count;
            end loop;
        end procedure wait_for_acquisition;

    begin

        rst_n        <= '0';
        sample_valid <= '0';
        enable       <= '0';

        trigger_level <= to_signed(16364, DATA_WIDTH);
        hysteresis    <= to_unsigned(10, DATA_WIDTH);
        delay_count   <= to_unsigned(6500, COUNT_WIDTH);
        window_count  <= to_unsigned(12500, COUNT_WIDTH);
        edge_sel      <= '0';

        wait_clock_cycles(8);

        wait until falling_edge(clk);

        rst_n        <= '1';
        sample_valid <= '1';

        wait_clock_cycles(4);

        enable <= '1';

        wait_for_acquisition(2000);

        wait until falling_edge(clk);

        enable <= '0';

        wait_clock_cycles(5);

        assert armed = '0'
            report "Trigger remained armed while disabled"
            severity failure;

        assert busy = '0'
            report "Delay/window generator remained busy while disabled"
            severity failure;

        wait until falling_edge(clk);

        edge_sel     <= '1';
        delay_count  <= to_unsigned(3, COUNT_WIDTH);
        window_count <= to_unsigned(12, COUNT_WIDTH);
        enable       <= '1';

        wait_for_acquisition(2000);

        wait until falling_edge(clk);

        enable <= '0';

        wait_clock_cycles(5);

        assert acquisition_count = 2
            report "Unexpected number of completed acquisitions"
            severity failure;

        report "All continuous ADC waveform tests passed"
            severity note;

        wait;

    end process stimulus;

    timeout : process
    begin
        wait for 320 ms;

        assert false
            report "Simulation timeout"
            severity failure;
    end process timeout;

end architecture sim;