library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity adc_acquisition_top is
    generic (
        DATA_WIDTH  : positive := 14;
        ACC_WIDTH   : positive := 32;
        COUNT_WIDTH : positive := 32
    );
    port (
        clk_i            : in  std_logic;
        rst_n_i          : in  std_logic;
        clk_dac_i        : in  std_logic;
        rst_dac_i        : in  std_logic;
        sample_valid_i   : in  std_logic;
        trigger_sample_i : in  signed(DATA_WIDTH - 1 downto 0);
        accum_sample_i   : in  signed(DATA_WIDTH - 1 downto 0);
        trigger_level_i  : in  signed(DATA_WIDTH - 1 downto 0);
        hysteresis_i     : in  unsigned(DATA_WIDTH - 1 downto 0);
        trigger_count_i  : in  unsigned(ACC_WIDTH - 1 downto 0);
        edge_sel_i       : in  std_logic;
        enable_i         : in  std_logic;
        delay_count_i    : in  unsigned(COUNT_WIDTH - 1 downto 0);
        window_count_i   : in  unsigned(COUNT_WIDTH - 1 downto 0);
        ramp_vmax_i      : in  signed(DATA_WIDTH - 1 downto 0);
        ramp_period_i    : in unsigned(COUNT_WIDTH -1 downto 0);
        ramp_data_o      : out signed(DATA_WIDTH-1 downto 0);
        ramp_window_o    : out std_logic;
        trigger_o        : out std_logic;
        trigger_latched  : out std_logic;
        trigger_long_o   : out std_logic;
        armed_o          : out std_logic;
        window_o         : out std_logic;
        busy_o           : out std_logic;
        window_start_o   : out std_logic;
        window_done_o    : out std_logic;
        data_o           : out signed(ACC_WIDTH - 1 downto 0);
        data_valid_o     : out std_logic;
        trigger_count_reg: out unsigned(ACC_WIDTH - 1 downto 0)

   

    );
end entity adc_acquisition_top;

architecture rtl of adc_acquisition_top is

    signal trigger_s      : std_logic;
    signal armed_s        : std_logic;
    signal window_s       : std_logic;
    signal busy_s         : std_logic;
    signal window_start_s : std_logic;
    signal window_done_s  : std_logic;
    signal data_valid_s   : std_logic;
    signal trigger_long_s : std_logic;
    
    --for cdc
    signal ramp_period_dac : std_logic_vector(31 downto 0);
    
    signal ramp_vmax_dac : std_logic_vector(13 downto 0);
    signal enable_dac    : std_logic;
    
    signal rst_dac       : std_logic :='1';
    

begin

    u_adc_trigger : entity work.adc_trigger
        generic map (
            DATA_WIDTH => DATA_WIDTH
        )
        port map (
            clk_i           => clk_i,
            rst_n_i         => rst_n_i,
            sample_valid_i  => sample_valid_i,
            sample_i        => trigger_sample_i,
            trigger_level_i => trigger_level_i,
            hysteresis_i    => hysteresis_i,
            edge_sel_i      => edge_sel_i,
            enable_i        => enable_i,
            trigger_o       => trigger_s,
            trigger_latched => trigger_latched,
            armed_o         => armed_s
        );

    u_trigger_delay_window : entity work.trigger_delay_window
        generic map (
            COUNT_WIDTH => COUNT_WIDTH
        )
        port map (
            clk_i          => clk_i,
            rst_n_i        => rst_n_i,
            trigger_i      => trigger_s,
            delay_count_i  => delay_count_i,
            window_count_i => window_count_i,
            enable_i       => enable_i,
            window_o       => window_s,
            busy_o         => busy_s,
            window_start_o => window_start_s,
            window_done_o  => window_done_s
        );

    u_boxcar_accumulator : entity work.boxcar_accumulator
        generic map (
            DATA_WIDTH => DATA_WIDTH,
            ACC_WIDTH  => ACC_WIDTH
        )
        port map (
            clk_i       => clk_i,
            rst_n_i     => rst_n_i,
            window_i    => window_s,
            sample_i    => accum_sample_i,
            data_o      => open,
            sum_valid_o => open
        );
       
        u_boxcar_detector : entity work. boxcar_detector
        generic map (
            DATA_WIDTH => DATA_WIDTH,
            OUT_WIDTH  => 32
        )
        port map (
            clk_i       => clk_i,
            rst_n_i     => rst_n_i,
            window_i    => window_s,
            sample_i    => accum_sample_i,
            trigger_i   => trigger_s,
            enable_i   =>  enable_i,
            max_o      => data_o,
            min_o      => open,
            abs_peak_o => open,
            peak_valid_o=>data_valid_s,
            trigger_count_reg =>trigger_count_reg,
            peak_count_reg => open
            
            
        );
        
        
         u_trigger_count_pulse : entity work.trigger_count_pulse
        generic map (
            COUNT_WIDTH => 32,
            WAIT_N_CLK  => 6
        )
        port map (
            clk_i           => clk_i,
            rst_n_i         => rst_n_i,
            enable_i        => enable_i,
            trigger_i       => trigger_s,
            trigger_count_i => trigger_count_i,
            trigger_long_o  => trigger_long_s
        );
            
            
        -- do cdc for dac inputs
        rst_dac <= not rst_n_i;
        period_cdc_inst : entity work.data_cdc
        generic map (
         DATA_WIDTH => 32
         )
        port map (
            src_clk_i => clk_i,
            src_rst_i => rst_dac,

            dst_clk_i => clk_dac_i,
            dst_rst_i => rst_dac_i,

            data_i    => std_logic_vector(ramp_period_i),
            data_o    => ramp_period_dac
        );  
        
       vmax_cdc_inst : entity work.data_cdc
        generic map (
         DATA_WIDTH => 14
         )
        port map (
            src_clk_i => clk_i,
            src_rst_i => rst_dac,

            dst_clk_i => clk_dac_i,
            dst_rst_i => rst_dac_i,

            data_i    => std_logic_vector(ramp_vmax_i),
            data_o    => ramp_vmax_dac
        );    
        
    

        enable_cdc_inst : entity work.pulse_cdc
        port map (
            adc_clk_i => clk_i,
            adc_rstn_i => rst_n_i,
            enable_i  => enable_i,

            dac_clk_i => clk_dac_i,
            dac_rst_i => rst_dac_i,
            enable_o  => enable_dac
         );
        
        
        u_ramp_generator: entity work.ramp_generator
        port map (
            clk_i               => clk_dac_i,
            rst_i               => rst_dac_i,
            enable_i            => enable_dac,
            vmax_i              => signed(ramp_vmax_dac),  --ramp_vmax_i
            period_i            => unsigned(ramp_period_dac), --ramp_period_i
            ramp_o              => ramp_data_o,
            ramp_start_window_o => ramp_window_o
        );



    trigger_o      <= trigger_s;
    armed_o        <= armed_s;
    window_o       <= window_s;
    busy_o         <= busy_s;
    window_start_o <= window_start_s;
    window_done_o  <= window_done_s;
    data_valid_o   <= data_valid_s;
    
    trigger_long_o <= trigger_long_s;

end architecture rtl;