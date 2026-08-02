library ieee;
use ieee.std_logic_1164.all;

entity pulse_cdc is
    port (
        -- Source: ADC clock domain
        adc_clk_i    : in  std_logic;
        adc_rstn_i    : in  std_logic;
        enable_i     : in  std_logic;

        -- Destination: DAC clock domain
        dac_clk_i    : in  std_logic;
        dac_rst_i    : in  std_logic;
        enable_o     : out std_logic
    );
end entity pulse_cdc;


architecture rtl of pulse_cdc is

    -- Source-domain rising-edge detection
    signal enable_d_reg : std_logic := '0';

    -- Toggles once for every rising edge of enable_i
    signal event_toggle_reg : std_logic := '0';

    -- Toggle synchronizer in DAC domain
    signal toggle_sync_1_reg : std_logic := '0';
    signal toggle_sync_2_reg : std_logic := '0';
    signal toggle_sync_3_reg : std_logic := '0';

begin

    ------------------------------------------------------------
    -- ADC clock domain
    --
    -- Detect rising edge of enable_i and toggle event_toggle_reg.
    ------------------------------------------------------------
    process(adc_clk_i)
    begin
        if rising_edge(adc_clk_i) then
            if adc_rstn_i = '0' then
                enable_d_reg    <= '0';
                event_toggle_reg <= '0';

            else
                enable_d_reg <= enable_i;

                if enable_i = '1' and enable_d_reg = '0' then
                    event_toggle_reg <= not event_toggle_reg;
                end if;

            end if;
        end if;
    end process;


    ------------------------------------------------------------
    -- DAC clock domain
    --
    -- Synchronize the toggle through flip-flops.
    ------------------------------------------------------------
    process(dac_clk_i)
    begin
        if rising_edge(dac_clk_i) then
            if dac_rst_i = '1' then
                toggle_sync_1_reg <= '0';
                toggle_sync_2_reg <= '0';
                toggle_sync_3_reg <= '0';

            else
                toggle_sync_1_reg <= event_toggle_reg;
                toggle_sync_2_reg <= toggle_sync_1_reg;
                toggle_sync_3_reg <= toggle_sync_2_reg;

            end if;
        end if;
    end process;


    ------------------------------------------------------------
    -- One DAC-clock pulse for each ADC-domain rising edge
    ------------------------------------------------------------
    enable_o <= toggle_sync_2_reg xor toggle_sync_3_reg;

end architecture rtl;