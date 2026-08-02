library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity trigger_count_pulse is
    generic (
        COUNT_WIDTH : positive := 32;
        WAIT_N_CLK  : positive := 6
    );
    port (
        clk_i           : in  std_logic;
        rst_n_i         : in  std_logic;
        enable_i        : in  std_logic;
        trigger_i       : in  std_logic;
        trigger_count_i : in  unsigned(COUNT_WIDTH - 1 downto 0);
        trigger_long_o  : out std_logic
    );
end entity trigger_count_pulse;

architecture rtl of trigger_count_pulse is

    signal enable_d_r       : std_logic := '0';
    signal trigger_d_r      : std_logic := '0';

    signal counting_r       : std_logic := '0';
    signal trigger_long_r   : std_logic := '0';

    signal event_count_r    : unsigned(COUNT_WIDTH - 1 downto 0)
                            := (others => '0');

    signal target_count_r   : unsigned(COUNT_WIDTH - 1 downto 0)
                            := (others => '0');

    signal pulse_count_r    : natural range 0 to WAIT_N_CLK - 1 := 0;

begin

    process (clk_i)
        variable enable_rise_v  : boolean;
        variable trigger_rise_v : boolean;
    begin
        if rising_edge(clk_i) then
            if rst_n_i = '0' then
                enable_d_r      <= '0';
                trigger_d_r     <= '0';

                counting_r      <= '0';
                trigger_long_r  <= '0';

                event_count_r   <= (others => '0');
                target_count_r  <= (others => '0');
                pulse_count_r   <= 0;

            else
                ------------------------------------------------------------
                -- Edge detection
                ------------------------------------------------------------
                enable_rise_v :=
                    (enable_i = '1') and (enable_d_r = '0');

                trigger_rise_v :=
                    (trigger_i = '1') and (trigger_d_r = '0');

                enable_d_r  <= enable_i;
                trigger_d_r <= trigger_i;

                ------------------------------------------------------------
                -- Rising edge of enable_i starts a new acquisition
                ------------------------------------------------------------
                if enable_rise_v then
                    event_count_r  <= (others => '0');
                    target_count_r <= trigger_count_i;
                    pulse_count_r  <= 0;

                    -- Define a target count of zero as an immediate pulse
                    if trigger_count_i = to_unsigned(0, COUNT_WIDTH) then
                        counting_r     <= '0';
                        trigger_long_r <= '1';
                    else
                        counting_r     <= '1';
                        trigger_long_r <= '0';
                    end if;

                else
                    --------------------------------------------------------
                    -- Maintain the long trigger pulse for WAIT_N_CLK cycles
                    --------------------------------------------------------
                    if trigger_long_r = '1' then
                        if pulse_count_r = WAIT_N_CLK - 1 then
                            trigger_long_r <= '0';
                            pulse_count_r  <= 0;
                        else
                            pulse_count_r <= pulse_count_r + 1;
                        end if;
                    end if;

                    --------------------------------------------------------
                    -- Count rising edges of trigger_i
                    --------------------------------------------------------
                    if counting_r = '1' and trigger_rise_v then

                        -- event_count_r starts at zero, so the target is
                        -- reached when the current count is target - 1.
                        if event_count_r =
                           target_count_r -
                           to_unsigned(1, COUNT_WIDTH) then

                            event_count_r  <= target_count_r;
                            counting_r     <= '0';

                            trigger_long_r <= '1';
                            pulse_count_r  <= 0;

                        else
                            event_count_r <=
                                event_count_r +
                                to_unsigned(1, COUNT_WIDTH);
                        end if;

                    end if;
                end if;
            end if;
        end if;
    end process;

    trigger_long_o <= trigger_long_r;

end architecture rtl;