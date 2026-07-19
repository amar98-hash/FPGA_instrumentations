library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity rom_test is
    port (
        clk    : in  std_logic;
        resetn : in  std_logic;
        data   : out std_logic_vector(7 downto 0)
    );
end entity;

architecture rtl of rom_test is

    type rom_t is array (0 to 15) of std_logic_vector(7 downto 0);

    constant ROM : rom_t := (
        x"11", x"22", x"33", x"44",
        x"55", x"66", x"77", x"88",
        x"99", x"AA", x"BB", x"CC",
        x"DD", x"EE", x"FF", x"00"
    );

    signal addr    : unsigned(3 downto 0)  := (others => '0');
    signal counter : unsigned(25 downto 0) := (others => '0');

begin

    process(clk)
    begin
        if rising_edge(clk) then
            if resetn = '0' then
                addr    <= (others => '0');
                counter <= (others => '0');
                data    <= (others => '0');
            else
                if counter = 62_499_999 then
                    counter <= (others => '0');
                    addr <= addr + 1;
                else
                    counter <= counter + 1;
                end if;

                data <= ROM(to_integer(addr));
            end if;
        end if;
    end process;

end architecture;