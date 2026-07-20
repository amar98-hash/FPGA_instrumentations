library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity boxcar_accumulator is
    generic (
        DATA_WIDTH : positive := 14;
        ACC_WIDTH  : positive := 32
    );
    port (
        clk_i       : in  std_logic;
        rst_n_i     : in  std_logic;
        window_i    : in  std_logic;
        sample_i    : in  signed(DATA_WIDTH - 1 downto 0);
        data_o      : out signed(ACC_WIDTH - 1 downto 0);
        sum_valid_o : out std_logic
    );
end entity boxcar_accumulator;

architecture rtl of boxcar_accumulator is

    signal accumulator_reg     : signed(ACC_WIDTH - 1 downto 0) := (others => '0');
    signal data_reg            : signed(ACC_WIDTH - 1 downto 0) := (others => '0');
    signal previous_window_reg : std_logic                      := '0';

begin

    assert ACC_WIDTH >= DATA_WIDTH
        report "ACC_WIDTH must be greater than or equal to DATA_WIDTH"
        severity failure;

    process (clk_i, rst_n_i)
    begin
        if rst_n_i = '0' then

            accumulator_reg     <= (others => '0');
            data_reg            <= (others => '0');
            previous_window_reg <= '0';
            sum_valid_o         <= '0';

        elsif rising_edge(clk_i) then

            sum_valid_o <= '0';

            if window_i = '1' then

                accumulator_reg <= accumulator_reg +
                                   resize(sample_i, ACC_WIDTH);

            elsif previous_window_reg = '1' then

                data_reg        <= accumulator_reg;
                accumulator_reg <= (others => '0');
                sum_valid_o     <= '1';

            else

                accumulator_reg <= (others => '0');

            end if;

            previous_window_reg <= window_i;

        end if;
    end process;

    data_o <= data_reg;

end architecture rtl;