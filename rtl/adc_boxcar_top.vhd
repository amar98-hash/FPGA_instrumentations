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
        sample_valid_i   : in  std_logic;
        trigger_sample_i : in  signed(DATA_WIDTH - 1 downto 0);
        accum_sample_i   : in  signed(DATA_WIDTH - 1 downto 0);
        trigger_level_i  : in  signed(DATA_WIDTH - 1 downto 0);
        hysteresis_i     : in  unsigned(DATA_WIDTH - 1 downto 0);
        edge_sel_i       : in  std_logic;
        enable_i         : in  std_logic;
        delay_count_i    : in  unsigned(COUNT_WIDTH - 1 downto 0);
        window_count_i   : in  unsigned(COUNT_WIDTH - 1 downto 0);
        trigger_o        : out std_logic;
        armed_o          : out std_logic;
        window_o         : out std_logic;
        busy_o           : out std_logic;
        window_start_o   : out std_logic;
        window_done_o    : out std_logic;
        data_o           : out signed(ACC_WIDTH - 1 downto 0);
        data_valid_o     : out std_logic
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
            data_o      => data_o,
            sum_valid_o => data_valid_s
        );

    trigger_o      <= trigger_s;
    armed_o        <= armed_s;
    window_o       <= window_s;
    busy_o         <= busy_s;
    window_start_o <= window_start_s;
    window_done_o  <= window_done_s;
    data_valid_o   <= data_valid_s;

end architecture rtl;