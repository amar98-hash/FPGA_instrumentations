library ieee;
use ieee.std_logic_1164.all;

entity data_cdc is
    generic (
        DATA_WIDTH : positive := 32
    );
    port (
        -- Source clock domain
        src_clk_i : in  std_logic;
        src_rst_i : in  std_logic;

        -- Destination clock domain
        dst_clk_i : in  std_logic;
        dst_rst_i : in  std_logic;

        -- Input data in source clock domain
        data_i    : in  std_logic_vector(DATA_WIDTH - 1 downto 0);

        -- Synchronized data in destination clock domain
        data_o    : out std_logic_vector(DATA_WIDTH - 1 downto 0)
    );
end entity data_cdc;


architecture rtl of data_cdc is

    ------------------------------------------------------------
    -- Source-domain registers
    ------------------------------------------------------------
    signal src_data_reg      : std_logic_vector(DATA_WIDTH - 1 downto 0) :=
                               (others => '0');

    signal src_last_data_reg : std_logic_vector(DATA_WIDTH - 1 downto 0) :=
                               (others => '0');

    signal src_req_toggle    : std_logic := '0';

    signal src_pending_reg   : std_logic := '0';


    ------------------------------------------------------------
    -- Acknowledge synchronization into source clock domain
    ------------------------------------------------------------
    signal ack_sync_1_reg : std_logic := '0';
    signal ack_sync_2_reg : std_logic := '0';


    ------------------------------------------------------------
    -- Request synchronization into destination clock domain
    ------------------------------------------------------------
    signal req_sync_1_reg : std_logic := '0';
    signal req_sync_2_reg : std_logic := '0';
    signal req_seen_reg   : std_logic := '0';


    ------------------------------------------------------------
    -- Destination-domain registers
    ------------------------------------------------------------
    signal dst_data_reg   : std_logic_vector(DATA_WIDTH - 1 downto 0) :=
                            (others => '0');

    signal dst_ack_toggle : std_logic := '0';
    
  
    

begin
    

    data_o <= dst_data_reg;


    ------------------------------------------------------------
    -- Synchronize destination acknowledge toggle into source
    ------------------------------------------------------------
    process(src_clk_i)
    begin
        if rising_edge(src_clk_i) then
            if src_rst_i = '1' then
                ack_sync_1_reg <= '0';
                ack_sync_2_reg <= '0';
            else
                ack_sync_1_reg <= dst_ack_toggle;
                ack_sync_2_reg <= ack_sync_1_reg;
            end if;
        end if;
    end process;


    ------------------------------------------------------------
    -- Source-domain control
    --
    -- src_data_reg remains unchanged while the destination
    -- captures it.
    ------------------------------------------------------------
    process(src_clk_i)
    begin
        if rising_edge(src_clk_i) then
            if src_rst_i = '1' then
                src_data_reg      <= (others => '0');
                src_last_data_reg <= (others => '0');
                src_req_toggle    <= '0';
                src_pending_reg   <= '0';

            else

                ------------------------------------------------
                -- Remember that input data has changed
                ------------------------------------------------
                if data_i /= src_last_data_reg then
                    src_last_data_reg <= data_i;
                    src_pending_reg   <= '1';
                end if;


                ------------------------------------------------
                -- Start a transfer when no previous transfer
                -- is waiting for acknowledgement
                ------------------------------------------------
                if src_pending_reg = '1' and
                   ack_sync_2_reg = src_req_toggle then

                    src_data_reg    <= src_last_data_reg;
                    src_req_toggle  <= not src_req_toggle;
                    src_pending_reg <= '0';

                end if;

            end if;
        end if;
    end process;


    ------------------------------------------------------------
    -- Synchronize source request toggle into destination
    ------------------------------------------------------------
    process(dst_clk_i)
    begin
        if rising_edge(dst_clk_i) then
            if dst_rst_i = '1' then
                req_sync_1_reg <= '0';
                req_sync_2_reg <= '0';
            else
                req_sync_1_reg <= src_req_toggle;
                req_sync_2_reg <= req_sync_1_reg;
            end if;
        end if;
    end process;


    ------------------------------------------------------------
    -- Destination-domain data capture
    ------------------------------------------------------------
    process(dst_clk_i)
    begin
        if rising_edge(dst_clk_i) then
            if dst_rst_i = '1' then
                dst_data_reg   <= (others => '0');
                req_seen_reg   <= '0';
                dst_ack_toggle <= '0';

            else

                ------------------------------------------------
                -- A changed request toggle indicates that
                -- src_data_reg contains a new stable word
                ------------------------------------------------
                if req_sync_2_reg /= req_seen_reg then

                    dst_data_reg   <= src_data_reg;
                    req_seen_reg   <= req_sync_2_reg;
                    dst_ack_toggle <= req_sync_2_reg;

                end if;

            end if;
        end if;
    end process;

end architecture rtl;