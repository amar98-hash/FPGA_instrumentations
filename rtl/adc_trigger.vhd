library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity adc_trigger is
    generic (
        DATA_WIDTH : positive := 14
    );
    port (
        clk_i           : in  std_logic;
        rst_n_i         : in  std_logic;
        sample_valid_i  : in  std_logic;
        sample_i        : in  signed(DATA_WIDTH - 1 downto 0);
        trigger_level_i : in  signed(DATA_WIDTH - 1 downto 0);
        hysteresis_i    : in  unsigned(DATA_WIDTH - 1 downto 0);
        edge_sel_i      : in  std_logic;
        enable_i        : in  std_logic;
        trigger_o       : out std_logic;
        trigger_latched : out std_logic;
        armed_o         : out std_logic
    );
end entity adc_trigger;

architecture rtl of adc_trigger is

    constant EXT_WIDTH : positive := DATA_WIDTH + 1;

    signal armed_reg   : std_logic := '0';
    signal trigger_reg : std_logic := '0';
    signal trigger     : std_logic := '0';

begin

    process (clk_i, rst_n_i)
        variable sample_ext     : signed(EXT_WIDTH - 1 downto 0);
        variable level_ext      : signed(EXT_WIDTH - 1 downto 0);
        variable hysteresis_ext : signed(EXT_WIDTH - 1 downto 0);
        variable lower_level    : signed(EXT_WIDTH - 1 downto 0);
        variable upper_level    : signed(EXT_WIDTH - 1 downto 0);
    begin
        if rst_n_i = '0' then
            armed_reg <= '0';
            trigger <= '0';

        elsif rising_edge(clk_i) then
            trigger <= '0';

            if enable_i = '0' then
                armed_reg <= '0';

            elsif sample_valid_i = '1' then
                sample_ext     := resize(sample_i, EXT_WIDTH);
                level_ext      := resize(trigger_level_i, EXT_WIDTH);
                hysteresis_ext := signed(resize(hysteresis_i, EXT_WIDTH));

                lower_level := level_ext - hysteresis_ext;
                upper_level := level_ext + hysteresis_ext;

                if edge_sel_i = '0' then
                    if armed_reg = '0' then
                        if sample_ext <= lower_level then
                            armed_reg <= '1';
                        end if;
                    elsif sample_ext >= upper_level then
                        armed_reg <= '0';
                        trigger <= '1';
                    end if;

                else
                    if armed_reg = '0' then
                        if sample_ext >= upper_level then
                            armed_reg <= '1';
                        end if;
                    elsif sample_ext <= lower_level then
                        armed_reg <= '0';
                        trigger <= '1';
                    end if;
                end if;
            end if;
        end if;
    end process;

    armed_o <= armed_reg;
   
   
    --delayed or latched trigger 
    process(clk_i)
    begin
        if rising_edge(clk_i) then
            if rst_n_i = '0' then
                trigger_reg <= '0';
            
            
            elsif enable_i = '0' then
                trigger_reg <= '0';
            
            elsif trigger = '1' then
                trigger_reg <= '1';

            end if;
        end if;
    end process;

    
    
    trigger_latched <= trigger_reg;
    trigger_o       <= trigger;   

end architecture rtl;