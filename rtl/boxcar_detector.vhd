library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity boxcar_detector is
    generic (
        DATA_WIDTH : positive := 14;
        OUT_WIDTH  : positive := 32
    );
    port (
        clk_i        : in  std_logic;
        rst_n_i      : in  std_logic;
        trigger_i    : in  std_logic;
        enable_i     : in std_logic;
        window_i     : in  std_logic;
        sample_i     : in  signed(DATA_WIDTH - 1 downto 0);

        max_o        : out signed(OUT_WIDTH - 1 downto 0);
        min_o        : out signed(OUT_WIDTH - 1 downto 0);
        abs_peak_o   : out unsigned(OUT_WIDTH - 1 downto 0);
        peak_valid_o : out std_logic;
        trigger_count_reg : out unsigned(OUT_WIDTH-1 downto 0);
        peak_count_reg : out unsigned(OUT_WIDTH-1 downto 0)
    );
end entity;

architecture rtl of boxcar_detector is

    constant SAMPLE_MAX : signed(DATA_WIDTH - 1 downto 0) :=
        to_signed((2 ** (DATA_WIDTH - 1)) - 1, DATA_WIDTH);

    constant SAMPLE_MIN : signed(DATA_WIDTH - 1 downto 0) :=
        to_signed(-(2 ** (DATA_WIDTH - 1)), DATA_WIDTH);

    signal max_work_reg      : signed(DATA_WIDTH - 1 downto 0) := SAMPLE_MIN;
    signal min_work_reg      : signed(DATA_WIDTH - 1 downto 0) := SAMPLE_MAX;
    signal abs_work_reg      : unsigned(DATA_WIDTH - 1 downto 0) := (others => '0');

    signal max_result_reg    : signed(OUT_WIDTH - 1 downto 0) := (others => '0');
    signal min_result_reg    : signed(OUT_WIDTH - 1 downto 0) := (others => '0');
    signal abs_result_reg    : unsigned(OUT_WIDTH - 1 downto 0) := (others => '0');

    signal previous_window_reg : std_logic := '0';
    
    signal trigger_index_reg : unsigned(31 downto 0);
    signal peak_index_reg    : unsigned(31 downto 0);
    
    signal trigger_prev  : std_logic := '0';
    signal trigger_count : unsigned(31 downto 0) := (others => '0');
    
    --signal trigger_count_reg   : unsigned(31 downto 0) := (others => '0');
    --signal trigger_count_out_reg : unsigned(31 downto 0) := (others => '0');
    
    signal peak_valid  : std_logic := '0';
    signal start_peak_counter  : std_logic := '0';
    signal peak_counter : unsigned(31 downto 0) := (others => '0');
    

begin
    
    peak_valid_o <= peak_valid ;
    
    process (clk_i, rst_n_i)
        variable sample_abs : unsigned(DATA_WIDTH - 1 downto 0);
    begin
        if rst_n_i = '0' then
            max_work_reg        <= SAMPLE_MIN;
            min_work_reg        <= SAMPLE_MAX;
            abs_work_reg        <= (others => '0');

            max_result_reg      <= (others => '0');
            min_result_reg      <= (others => '0');
            abs_result_reg      <= (others => '0');

            previous_window_reg <= '0';
            peak_valid        <= '0';

        elsif rising_edge(clk_i) then
            peak_valid <= '0';

            -- Safe absolute-value conversion, including the most-negative code.
            if sample_i = SAMPLE_MIN then
                sample_abs := to_unsigned(2 ** (DATA_WIDTH - 1), DATA_WIDTH);
            elsif sample_i < 0 then
                sample_abs := unsigned(-sample_i);
            else
                sample_abs := unsigned(sample_i);
            end if;

            if window_i = '1' then

                if previous_window_reg = '0' then
                    -- First sample of a new window.
                    max_work_reg <= sample_i;
                    min_work_reg <= sample_i;
                    abs_work_reg <= sample_abs;

                else
                    if sample_i > max_work_reg then
                        max_work_reg <= sample_i;
                    end if;

                    if sample_i < min_work_reg then
                        min_work_reg <= sample_i;
                    end if;

                    if sample_abs > abs_work_reg then
                        abs_work_reg <= sample_abs;
                    end if;
                end if;

            elsif previous_window_reg = '1' then
                -- First clock after the window closes.
                max_result_reg <= resize(max_work_reg, OUT_WIDTH);
                min_result_reg <= resize(min_work_reg, OUT_WIDTH);
                abs_result_reg <= resize(abs_work_reg, OUT_WIDTH);
                peak_valid   <= '1';

                max_work_reg <= SAMPLE_MIN;
                min_work_reg <= SAMPLE_MAX;
                abs_work_reg <= (others => '0');
            end if;

            previous_window_reg <= window_i;
        end if;
    end process;

    max_o      <= max_result_reg;
    min_o      <= min_result_reg;
    abs_peak_o <= abs_result_reg;
    
    


process (clk_i, rst_n_i)
begin
    if rst_n_i = '0' then
        trigger_prev  <= '0';
        trigger_count <= (others => '0');
        start_peak_counter <= '0';
        peak_counter <=(others=>'0');
        peak_count_reg <=(others=>'0');
        
       
    elsif rising_edge(clk_i) then
        trigger_prev <= trigger_i;

        -- Rising-edge detection
        if trigger_i = '1' and trigger_prev = '0' then
            peak_count_reg <=(others=>'0');
            start_peak_counter <= '1';
            trigger_count <= trigger_count + 1;
        elsif peak_valid='1' then
            peak_count_reg   <= peak_counter;
            start_peak_counter <='0';
            peak_counter       <= (others=>'0');
        end if;
        
        -- Rising-edge detection
        if start_peak_counter = '1' then
            peak_counter <= peak_counter+1;
        end if;
        
        if enable_i='0' then
            trigger_prev  <= '0';
            trigger_count <= (others => '0');
            start_peak_counter <= '0';
            peak_counter <=(others=>'0');
            peak_count_reg <=(others=>'0');
        end if;
        
    end if;
end process;




process (clk_i, rst_n_i)
begin
    if rst_n_i = '0' then
        trigger_count_reg <= (others => '0');

    elsif rising_edge(clk_i) then
        if peak_valid = '1' then
            trigger_count_reg <= trigger_count;
        end if;
    end if;
end process;
    

end architecture;