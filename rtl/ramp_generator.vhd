library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity ramp_generator is
    port (
        clk_i               : in  std_logic;
        rst_i              : in  std_logic;
        -- Rising edge starts one ramp
        enable_i            : in  std_logic;

        -- Upper ramp endpoint
        -- Signed 14-bit range: -8192 to +8191
        vmax_i              : in  signed(13 downto 0);

        -- Number of clock cycles in one complete ramp
        period_i            : in  unsigned(31 downto 0);

        -- Ramp output
        ramp_o              : out signed(13 downto 0);

        -- High while one ramp is running
        ramp_start_window_o : out std_logic
    );
end entity ramp_generator;


architecture rtl of ramp_generator is

    constant RAMP_MIN_C : signed(13 downto 0) :=
        to_signed(-8192, 14);

    signal enable_d_reg : std_logic := '0';
    signal running_reg  : std_logic := '0';
    signal finish_reg   : std_logic := '0';

    signal count_reg : unsigned(31 downto 0) :=
        (others => '0');

    signal ramp_reg : signed(13 downto 0) :=
        RAMP_MIN_C;

begin

    ramp_o              <= ramp_reg;
    ramp_start_window_o <= running_reg;


    process(clk_i)

        variable span_v       : unsigned(14 downto 0);
        variable product_v    : unsigned(46 downto 0);
        variable scaled_v     : unsigned(46 downto 0);
        variable ramp_value_v : signed(47 downto 0);

    begin
        if rising_edge(clk_i) then

            if rst_i = '1' then

                enable_d_reg <= '0';
                running_reg  <= '0';
                finish_reg   <= '0';
                count_reg    <= (others => '0');
                ramp_reg     <= RAMP_MIN_C;

            else

                -- Previous enable value for rising-edge detection
                enable_d_reg <= enable_i;


                --------------------------------------------------------
                -- Ramp is idle
                --------------------------------------------------------
                if running_reg = '0' then

                    count_reg  <= (others => '0');
                    ramp_reg   <= RAMP_MIN_C;
                    finish_reg <= '0';

                    -- Start only on rising edge of enable_i
                    if enable_i = '1' and enable_d_reg = '0' then
                        running_reg <= '1';
                    end if;


                --------------------------------------------------------
                -- Ramp is active
                --------------------------------------------------------
                else

                    ----------------------------------------------------
                    -- vmax_i was output during the previous clock.
                    -- Now return to the minimum and stop.
                    ----------------------------------------------------
                    if finish_reg = '1' then

                        count_reg   <= (others => '0');
                        ramp_reg    <= RAMP_MIN_C;
                        running_reg <= '0';
                        finish_reg  <= '0';


                    ----------------------------------------------------
                    -- Invalid or one-clock period
                    ----------------------------------------------------
                    elsif period_i <= to_unsigned(1, period_i'length) then

                        ramp_reg   <= vmax_i;
                        finish_reg <= '1';


                    ----------------------------------------------------
                    -- Generate the final vmax_i sample
                    ----------------------------------------------------
                    elsif count_reg >= period_i - 2 then

                        count_reg  <= period_i - 1;
                        ramp_reg   <= vmax_i;
                        finish_reg <= '1';


                    ----------------------------------------------------
                    -- Generate the next ramp sample
                    ----------------------------------------------------
                    else

                        count_reg <= count_reg + 1;

                        -- Span from -8192 to vmax_i
                        span_v :=
                            unsigned(
                                resize(vmax_i, 15)
                                + to_signed(8192, 15)
                            );

                        product_v :=
                            span_v * (count_reg + 1);

                        scaled_v :=
                            product_v /
                            resize(
                                period_i - 1,
                                product_v'length
                            );

                        ramp_value_v :=
                            to_signed(
                                -8192,
                                ramp_value_v'length
                            )
                            + signed(
                                resize(
                                    scaled_v,
                                    ramp_value_v'length
                                )
                            );

                        ramp_reg <= resize(
                            ramp_value_v,
                            ramp_reg'length
                        );

                    end if;

                end if;

            end if;
        end if;
    end process;

end architecture rtl; --final