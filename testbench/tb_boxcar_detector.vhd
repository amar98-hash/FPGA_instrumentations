library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_boxcar_detector is
end entity;

architecture sim of tb_boxcar_detector is

    constant DATA_WIDTH : positive := 14;
    constant OUT_WIDTH  : positive := 32;

    constant CLK_PERIOD : time := 8 ns;  -- 125 MHz

    signal clk_i        : std_logic := '0';
    signal rst_n_i      : std_logic := '0';
    signal window_i     : std_logic := '0';
    signal sample_i     : signed(DATA_WIDTH - 1 downto 0) := (others => '0');

    signal max_o        : signed(OUT_WIDTH - 1 downto 0);
    signal min_o        : signed(OUT_WIDTH - 1 downto 0);
    signal abs_peak_o   : unsigned(OUT_WIDTH - 1 downto 0);
    
    signal trigger_count_reg  : unsigned(OUT_WIDTH - 1 downto 0);
     signal peak_count_reg  : unsigned(OUT_WIDTH - 1 downto 0);
    signal peak_valid_o : std_logic;
    
    signal trigger_s : std_logic:='0';
    CONSTANT DELAY_CNT : INTEGER :=20;

begin

    --------------------------------------------------------------------
    -- Clock
    --------------------------------------------------------------------
    clk_i <= not clk_i after CLK_PERIOD / 2;

    --------------------------------------------------------------------
    -- DUT
    --------------------------------------------------------------------
    dut : entity work.boxcar_detector
        generic map (
            DATA_WIDTH => DATA_WIDTH,
            OUT_WIDTH  => OUT_WIDTH
        )
        port map (
            clk_i        => clk_i,
            rst_n_i      => rst_n_i,
            window_i     => window_i,
            sample_i     => sample_i,
            trigger_i    => trigger_s, 
            max_o        => max_o,
            min_o        => min_o,
            abs_peak_o   => abs_peak_o,
            peak_valid_o => peak_valid_o,
            trigger_count_reg => trigger_count_reg,
            peak_count_reg => peak_count_reg
        );

    --------------------------------------------------------------------
    -- Stimulus--trigger generator.
    --------------------------------------------------------------------
    process
    begin
    --wait until rising_edge(clk_i);
    --wait until rst_n_i='1';
    
    wait until rising_edge(clk_i);
    trigger_s <='1';
    wait until rising_edge(clk_i);
    trigger_s <='0';
    
    wait for 0.5 us;
    
    
    end process;
    
    stimulus : process

        procedure drive_sample(value : integer) is
        begin
            sample_i <= to_signed(value, DATA_WIDTH);
            wait until rising_edge(clk_i);
        end procedure;

    begin

        ----------------------------------------------------------------
        -- Reset
        ----------------------------------------------------------------
        rst_n_i <= '0';
        window_i <= '0';
        sample_i <= (others => '0');

        wait for 5 * CLK_PERIOD;
        wait until rising_edge(clk_i);

        rst_n_i <= '1';

        wait for 3 * CLK_PERIOD;
        
        wait until rising_edge(trigger_s);
        wait for DELAY_CNT*CLK_PERIOD;

        ----------------------------------------------------------------
        -- Samples outside the window must be ignored
        ----------------------------------------------------------------
        drive_sample(3000);
        drive_sample(-3000);

        ----------------------------------------------------------------
        -- Start acquisition window
        ----------------------------------------------------------------
        window_i <= '1';

        -- Rising triangular section: -1000 to +2000
        drive_sample(-1000);
        drive_sample(-750);
        drive_sample(-500);
        drive_sample(-250);
        drive_sample(0);
        drive_sample(250);
        drive_sample(500);
        drive_sample(750);
        drive_sample(1000);
        drive_sample(1250);
        drive_sample(1500);
        drive_sample(1750);
        drive_sample(2000);

        -- Falling triangular section: +1750 to -500
        drive_sample(1750);
        drive_sample(1500);
        drive_sample(1250);
        drive_sample(1000);
        drive_sample(750);
        drive_sample(500);
        drive_sample(250);
        drive_sample(0);
        drive_sample(-250);
        drive_sample(-500);

        ----------------------------------------------------------------
        -- End acquisition window
        ----------------------------------------------------------------
        window_i <= '0';
        sample_i <= (others => '0');

        -- Results are registered on this falling-window clock.
        wait until rising_edge(clk_i);
        wait for 1 ns;
        
        
        
        --repeat.
        wait until rising_edge(trigger_s);
        wait for DELAY_CNT*CLK_PERIOD;


        ----------------------------------------------------------------
        -- Start acquisition window
        ----------------------------------------------------------------
        window_i <= '1';

        -- Rising triangular section: -1000 to +2000
        drive_sample(-1000);
        drive_sample(-750);
        drive_sample(-500);
        drive_sample(-250);
        drive_sample(0);
        drive_sample(250);
        drive_sample(500);
        drive_sample(750);
        drive_sample(1000);
        drive_sample(1250);
        drive_sample(1500);
        drive_sample(1750);
        drive_sample(2000);

        -- Falling triangular section: +1750 to -500
        drive_sample(1750);
        drive_sample(1500);
        drive_sample(1250);
        drive_sample(1000);
        drive_sample(750);
        drive_sample(500);
        drive_sample(250);
        drive_sample(0);
        drive_sample(-250);
        drive_sample(-500);

        ----------------------------------------------------------------
        -- End acquisition window
        ----------------------------------------------------------------
        window_i <= '0';
        sample_i <= (others => '0');
        
        --repeat again.
         
        --repeat.
        wait until rising_edge(trigger_s);
        wait for DELAY_CNT*CLK_PERIOD;


        ----------------------------------------------------------------
        -- Start acquisition window
        ----------------------------------------------------------------
        window_i <= '1';

        -- Rising triangular section: -1000 to +2000
        drive_sample(-1000);
        drive_sample(-750);
        drive_sample(-500);
        drive_sample(-250);
        drive_sample(0);
        drive_sample(250);
        drive_sample(500);
        drive_sample(750);
        drive_sample(1000);
        drive_sample(1250);
        drive_sample(1500);
        drive_sample(1750);
        drive_sample(2000);

        -- Falling triangular section: +1750 to -500
        drive_sample(1750);
        drive_sample(1500);
        drive_sample(1250);
        drive_sample(1000);
        drive_sample(750);
        drive_sample(500);
        drive_sample(250);
        drive_sample(0);
        drive_sample(-250);
        drive_sample(-500);

        ----------------------------------------------------------------
        -- End acquisition window
        ----------------------------------------------------------------
        window_i <= '0';
        sample_i <= (others => '0');

        ----------------------------------------------------------------
        -- Check results
        ----------------------------------------------------------------
        assert peak_valid_o = '1'
            report "peak_valid_o was not asserted"
            severity error;

        assert to_integer(max_o) = 2000
            report "Incorrect maximum. Expected 2000, received " &
                   integer'image(to_integer(max_o))
            severity error;

        assert to_integer(min_o) = -1000
            report "Incorrect minimum. Expected -1000, received " &
                   integer'image(to_integer(min_o))
            severity error;

        assert to_integer(abs_peak_o) = 2000
            report "Incorrect absolute peak. Expected 2000, received " &
                   integer'image(to_integer(abs_peak_o))
            severity error;

        report "PASS: max = " &
               integer'image(to_integer(max_o)) &
               ", min = " &
               integer'image(to_integer(min_o)) &
               ", absolute peak = " &
               integer'image(to_integer(abs_peak_o))
            severity note;

        ----------------------------------------------------------------
        -- peak_valid_o should last one clock only
        ----------------------------------------------------------------
        wait until rising_edge(clk_i);
        wait for 1 ns;

        assert peak_valid_o = '0'
            report "peak_valid_o remained high for more than one clock"
            severity error;

        report "Simulation completed successfully."
            severity note;

        wait;
    end process;

end architecture;