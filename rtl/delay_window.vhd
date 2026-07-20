-- ============================================================================
-- File: trigger_delay_window.vhd
--
-- Description:
--   Generates a single acquisition window from an input trigger pulse.
--
-- Sequence:
--
--   trigger_i
--       |
--       |<------ delay_count_i clock periods ------>|
--                                                   |
--                                                   |<-- window_count_i -->|
--                                                   +======================+
--                                                        window_o = '1'
--
-- Count interpretation:
--
--   delay_count_i = 0:
--       window_o starts on the same rising clock edge that accepts trigger_i.
--
--   delay_count_i = 1:
--       window_o starts one complete clock period after the trigger.
--
--   window_count_i = 1:
--       window_o remains high for exactly one complete clock period.
--
--   window_count_i = 0:
--       no window is generated.
--
-- Retrigger behavior:
--   Triggers received while busy_o = '1' are ignored.
--
-- Clock-domain requirement:
--   trigger_i must already be synchronous to clk_i. If adc_trigger uses the
--   same clock, connect trigger_o directly to trigger_i.
--
-- VHDL standard:
--   VHDL-2008
-- ============================================================================

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity trigger_delay_window is
    generic (
        COUNT_WIDTH : positive := 32
    );
    port (
        clk_i          : in std_logic;
        rst_n_i        : in std_logic;

        trigger_i      : in std_logic;
        enable_i       : in std_logic;
        delay_count_i  : in unsigned(COUNT_WIDTH - 1 downto 0);
        window_count_i : in unsigned(COUNT_WIDTH - 1 downto 0);
        
        window_o       : out std_logic;
        busy_o         : out std_logic;

        window_start_o : out std_logic;
        window_done_o  : out std_logic
    );
end entity trigger_delay_window;

architecture rtl of trigger_delay_window is

    type state_t is (
        IDLE_STATE,
        DELAY_STATE,
        WINDOW_STATE
    );

    signal state_reg : state_t := IDLE_STATE;

    signal delay_remaining_reg : unsigned(
        COUNT_WIDTH - 1 downto 0
    ) := (others => '0');

    signal window_remaining_reg : unsigned(
        COUNT_WIDTH - 1 downto 0
    ) := (others => '0');

    constant ZERO_COUNT_C : unsigned(
        COUNT_WIDTH - 1 downto 0
    ) := (others => '0');

    constant ONE_COUNT_C : unsigned(
        COUNT_WIDTH - 1 downto 0
    ) := to_unsigned(1, COUNT_WIDTH);

begin

    process (clk_i, rst_n_i)
    begin
        if rst_n_i = '0' then

            state_reg <= IDLE_STATE;

            delay_remaining_reg  <= (others => '0');
            window_remaining_reg <= (others => '0');

            window_o       <= '0';
            window_start_o <= '0';
            window_done_o  <= '0';

        elsif rising_edge(clk_i) then

            window_start_o <= '0';
            window_done_o  <= '0';

            case state_reg is

                when IDLE_STATE =>

                    window_o <= '0';

                    if enable_i = '1' and trigger_i = '1' then

                        if window_count_i = ZERO_COUNT_C then

                            window_done_o <= '1';
                            state_reg     <= IDLE_STATE;

                        elsif delay_count_i = ZERO_COUNT_C then

                            window_remaining_reg <= window_count_i;

                            window_o       <= '1';
                            window_start_o <= '1';

                            state_reg <= WINDOW_STATE;

                        else

                            delay_remaining_reg <= delay_count_i;
                            state_reg           <= DELAY_STATE;

                        end if;

                    end if;

                when DELAY_STATE =>

                    window_o <= '0';

                    if delay_remaining_reg = ONE_COUNT_C then

                        delay_remaining_reg  <= ZERO_COUNT_C;
                        window_remaining_reg <= window_count_i;

                        window_o       <= '1';
                        window_start_o <= '1';

                        state_reg <= WINDOW_STATE;

                    else

                        delay_remaining_reg <=
                            delay_remaining_reg - ONE_COUNT_C;

                    end if;

                when WINDOW_STATE =>

                  
                    if window_remaining_reg = ONE_COUNT_C then

                        window_remaining_reg <= ZERO_COUNT_C;

                        window_o      <= '0';
                        window_done_o <= '1';

                        state_reg <= IDLE_STATE;

                    else

                        window_remaining_reg <=
                            window_remaining_reg - ONE_COUNT_C;

                        window_o <= '1';

                    end if;

            end case;
        end if;
    end process;

    busy_o <= '0' when state_reg = IDLE_STATE else '1';

end architecture rtl;