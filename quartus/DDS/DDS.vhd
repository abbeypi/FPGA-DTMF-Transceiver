library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

--goal of this file:
--1. create a clock of 8kHz following telephony industry standards (well above nyquist frequency)
--2. determine the corresponding tuning words (precalculated) for the current row/col frequency pair to the current keypad press

entity DDS is
    Port (
        FPGA_clk			: in  STD_LOGIC;                      -- 50 MHz system clock (PIN_P11 on DE10-Lite)
        reset   			: in  STD_LOGIC;                      -- Active-low reset (KEY0)
        keypad_index  	: in  STD_LOGIC_VECTOR(3 downto 0);   -- SW[3:0] simulating 4-bit keypad_index
        sev_seg      	: out STD_LOGIC_VECTOR(7 downto 0);   -- Active-low 7-segment display (HEX3)
        dac_out   		: out STD_LOGIC_VECTOR(3 downto 0)    -- 4-bit R-2R DAC GPIO pins (MSB = bit 3)
    );
end DDS;

architecture DDS_arc of DDS is

--1. Clock division 
--DIV_COUNT = ( FPGA_clk / f_s ) - 1 
--desired f_s = 8000 Hz

    constant DIV_COUNT   : integer := 6249;
    signal clk_div_cnt   : integer range 0 to DIV_COUNT := 0;
    signal sample_tick   : std_logic := '0';

--2. 16-Bit Tuning Words: M = round((f_out * 65536) / 8000)
-- 65536 = 2^16 where 16 is the bit-width of the phase accumulator 
-- 8000 = f_s the sampling frequency 

--Resolution/step-size = 8000 / 65536 = 0.1221 Hz

-- Low-group frequencies (Row select: keypad_index(3 downto 2))   			actual frequency:
    constant M_697HZ  : unsigned(15 downto 0) := to_unsigned(5710,  16); 	-- 697.02 Hz
    constant M_770HZ  : unsigned(15 downto 0) := to_unsigned(6308, 16); 	-- 770.02 Hz
    constant M_852HZ  : unsigned(15 downto 0) := to_unsigned(6980, 16); 	-- 852.05 Hz
    constant M_941HZ  : unsigned(15 downto 0) := to_unsigned(7709, 16); 	-- 941.04 Hz

-- High-group frequencies (Column select: keypad_index(1 downto 0))
    constant M_1209HZ : unsigned(15 downto 0) := to_unsigned(9904, 16); 	-- 1208.98 Hz
    constant M_1336HZ : unsigned(15 downto 0) := to_unsigned(10945, 16); 	-- 1336.06 Hz
    constant M_1477HZ : unsigned(15 downto 0) := to_unsigned(12100, 16); 	-- 1477.05 Hz
    constant M_1633HZ : unsigned(15 downto 0) := to_unsigned(13378, 16); 	-- 1633.06 Hz

    signal tuning_low  : unsigned(15 downto 0);
    signal tuning_high : unsigned(15 downto 0);

	 
-- 3. 16-Bit Phase Accumulators & 8-Bit ROM Addresses
    signal phase_low  : unsigned(15 downto 0) := (others => '0');		--16 bits for the full phase accumulator
    signal phase_high : unsigned(15 downto 0) := (others => '0');
    signal addr_low   : integer range 0 to 255; 							--8 bits for the addresses
    signal addr_high  : integer range 0 to 255;

-- 4. 256-Entry Signed 8-Bit Sine ROM LUT (-127 to +127)
    type sine_lut_type is array (0 to 255) of signed(7 downto 0);
    constant SINE_LUT : sine_lut_type := (
        to_signed(   0, 8), to_signed(   3, 8), to_signed(   6, 8), to_signed(   9, 8),
        to_signed(  12, 8), to_signed(  16, 8), to_signed(  19, 8), to_signed(  22, 8),
        to_signed(  25, 8), to_signed(  28, 8), to_signed(  31, 8), to_signed(  34, 8),
        to_signed(  37, 8), to_signed(  40, 8), to_signed(  43, 8), to_signed(  46, 8),
        to_signed(  49, 8), to_signed(  51, 8), to_signed(  54, 8), to_signed(  57, 8),
        to_signed(  60, 8), to_signed(  63, 8), to_signed(  65, 8), to_signed(  68, 8),
        to_signed(  71, 8), to_signed(  73, 8), to_signed(  76, 8), to_signed(  78, 8),
        to_signed(  81, 8), to_signed(  83, 8), to_signed(  85, 8), to_signed(  88, 8),
        to_signed(  90, 8), to_signed(  92, 8), to_signed(  94, 8), to_signed(  96, 8),
        to_signed(  98, 8), to_signed( 100, 8), to_signed( 102, 8), to_signed( 104, 8),
        to_signed( 106, 8), to_signed( 107, 8), to_signed( 109, 8), to_signed( 111, 8),
        to_signed( 112, 8), to_signed( 113, 8), to_signed( 115, 8), to_signed( 116, 8),
        to_signed( 117, 8), to_signed( 118, 8), to_signed( 120, 8), to_signed( 121, 8),
        to_signed( 122, 8), to_signed( 122, 8), to_signed( 123, 8), to_signed( 124, 8),
        to_signed( 125, 8), to_signed( 125, 8), to_signed( 126, 8), to_signed( 126, 8),
        to_signed( 126, 8), to_signed( 127, 8), to_signed( 127, 8), to_signed( 127, 8),
        to_signed( 127, 8), to_signed( 127, 8), to_signed( 127, 8), to_signed( 127, 8),
        to_signed( 126, 8), to_signed( 126, 8), to_signed( 126, 8), to_signed( 125, 8),
        to_signed( 125, 8), to_signed( 124, 8), to_signed( 123, 8), to_signed( 122, 8),
        to_signed( 122, 8), to_signed( 121, 8), to_signed( 120, 8), to_signed( 118, 8),
        to_signed( 117, 8), to_signed( 116, 8), to_signed( 115, 8), to_signed( 113, 8),
        to_signed( 112, 8), to_signed( 111, 8), to_signed( 109, 8), to_signed( 107, 8),
        to_signed( 106, 8), to_signed( 104, 8), to_signed( 102, 8), to_signed( 100, 8),
        to_signed(  98, 8), to_signed(  96, 8), to_signed(  94, 8), to_signed(  92, 8),
        to_signed(  90, 8), to_signed(  88, 8), to_signed(  85, 8), to_signed(  83, 8),
        to_signed(  81, 8), to_signed(  78, 8), to_signed(  76, 8), to_signed(  73, 8),
        to_signed(  71, 8), to_signed(  68, 8), to_signed(  65, 8), to_signed(  63, 8),
        to_signed(  60, 8), to_signed(  57, 8), to_signed(  54, 8), to_signed(  51, 8),
        to_signed(  49, 8), to_signed(  46, 8), to_signed(  43, 8), to_signed(  40, 8),
        to_signed(  37, 8), to_signed(  34, 8), to_signed(  31, 8), to_signed(  28, 8),
        to_signed(  25, 8), to_signed(  22, 8), to_signed(  19, 8), to_signed(  16, 8),
        to_signed(  12, 8), to_signed(   9, 8), to_signed(   6, 8), to_signed(   3, 8),
        to_signed(   0, 8), to_signed(  -3, 8), to_signed(  -6, 8), to_signed(  -9, 8),
        to_signed( -12, 8), to_signed( -16, 8), to_signed( -19, 8), to_signed( -22, 8),
        to_signed( -25, 8), to_signed( -28, 8), to_signed( -31, 8), to_signed( -34, 8),
        to_signed( -37, 8), to_signed( -40, 8), to_signed( -43, 8), to_signed( -46, 8),
        to_signed( -49, 8), to_signed( -51, 8), to_signed( -54, 8), to_signed( -57, 8),
        to_signed( -60, 8), to_signed( -63, 8), to_signed( -65, 8), to_signed( -68, 8),
        to_signed( -71, 8), to_signed( -73, 8), to_signed( -76, 8), to_signed( -78, 8),
        to_signed( -81, 8), to_signed( -83, 8), to_signed( -85, 8), to_signed( -88, 8),
        to_signed( -90, 8), to_signed( -92, 8), to_signed( -94, 8), to_signed( -96, 8),
        to_signed( -98, 8), to_signed(-100, 8), to_signed(-102, 8), to_signed(-104, 8),
        to_signed(-106, 8), to_signed(-107, 8), to_signed(-109, 8), to_signed(-111, 8),
        to_signed(-112, 8), to_signed(-113, 8), to_signed(-115, 8), to_signed(-116, 8),
        to_signed(-117, 8), to_signed(-118, 8), to_signed(-120, 8), to_signed(-121, 8),
        to_signed(-122, 8), to_signed(-122, 8), to_signed(-123, 8), to_signed(-124, 8),
        to_signed(-125, 8), to_signed(-125, 8), to_signed(-126, 8), to_signed(-126, 8),
        to_signed(-126, 8), to_signed(-127, 8), to_signed(-127, 8), to_signed(-127, 8),
        to_signed(-127, 8), to_signed(-127, 8), to_signed(-127, 8), to_signed(-127, 8),
        to_signed(-126, 8), to_signed(-126, 8), to_signed(-126, 8), to_signed(-125, 8),
        to_signed(-125, 8), to_signed(-124, 8), to_signed(-123, 8), to_signed(-122, 8),
        to_signed(-122, 8), to_signed(-121, 8), to_signed(-120, 8), to_signed(-118, 8),
        to_signed(-117, 8), to_signed(-116, 8), to_signed(-115, 8), to_signed(-113, 8),
        to_signed(-112, 8), to_signed(-111, 8), to_signed(-109, 8), to_signed(-107, 8),
        to_signed(-106, 8), to_signed(-104, 8), to_signed(-102, 8), to_signed(-100, 8),
        to_signed( -98, 8), to_signed( -96, 8), to_signed( -94, 8), to_signed( -92, 8),
        to_signed( -90, 8), to_signed( -88, 8), to_signed( -85, 8), to_signed( -83, 8),
        to_signed( -81, 8), to_signed( -78, 8), to_signed( -76, 8), to_signed( -73, 8),
        to_signed( -71, 8), to_signed( -68, 8), to_signed( -65, 8), to_signed( -63, 8),
        to_signed( -60, 8), to_signed( -57, 8), to_signed( -54, 8), to_signed( -51, 8),
        to_signed( -49, 8), to_signed( -46, 8), to_signed( -43, 8), to_signed( -40, 8),
        to_signed( -37, 8), to_signed( -34, 8), to_signed( -31, 8), to_signed( -28, 8),
        to_signed( -25, 8), to_signed( -22, 8), to_signed( -19, 8), to_signed( -16, 8),
        to_signed( -12, 8), to_signed(  -9, 8), to_signed(  -6, 8), to_signed(  -3, 8)
    );

-- 5. Wave Samples, Superposition & Offset Binary Signals
    signal sin_low        : signed(7 downto 0) := (others => '0'); --8-bit signed 2's complement
    signal sin_high       : signed(7 downto 0) := (others => '0'); --8-bit signed 2's complement
    signal sum_9bit       : signed(8 downto 0); --adding 1 extra bit to prevent overflow and clipping
    signal mixed_signed   : signed(7 downto 0); --removing the extra bit once added
    signal offset_bin_8b  : std_logic_vector(7 downto 0);

begin


--Tuning Word MUXes (combinational = no process)
    with keypad_index(3 downto 2) select
        tuning_low <= M_697HZ when "00",
                      M_770HZ when "01",
                      M_852HZ when "10",
                      M_941HZ when others;

    with keypad_index(1 downto 0) select
        tuning_high <= M_1209HZ when "00",
                       M_1336HZ when "01",
                       M_1477HZ when "10",
                       M_1633HZ when others;

--8 kHz Sample Clock Divider (synchronous = process)
    process(FPGA_clk, reset)
    begin
        if reset = '0' then
            clk_div_cnt <= 0;
            sample_tick <= '0';
        elsif rising_edge(FPGA_clk) then
            if clk_div_cnt = DIV_COUNT then
                clk_div_cnt <= 0;
                sample_tick <= '1';
            else
                clk_div_cnt <= clk_div_cnt + 1;
                sample_tick <= '0';
            end if;
        end if;
    end process;


--Dual phase accumulators & synchronous sine ROM lookup = process
--Dual: 1 phase accumulator to track the high frequency sample and 1 to track the low frequency sample
    addr_low  <= to_integer(phase_low(15 downto 8));
    addr_high <= to_integer(phase_high(15 downto 8));

    process(FPGA_clk, reset)
    begin
        if reset = '0' then
            phase_low  <= (others => '0');
            phase_high <= (others => '0');
            sin_low    <= (others => '0');
            sin_high   <= (others => '0');
        elsif rising_edge(FPGA_clk) then
            if sample_tick = '1' then
                phase_low  <= phase_low + tuning_low;
                phase_high <= phase_high + tuning_high;
                sin_low    <= SINE_LUT(addr_low);
                sin_high   <= SINE_LUT(addr_high);
            end if;
        end if;
    end process;

-- Sign-Extended Superposition -> Offset Binary -> 4-Bit R-2R DAC
    -- 1. Sign-extend to 9 bits so (-127 + -127 = -254) never overflows
    sum_9bit <= resize(sin_low, 9) + resize(sin_high, 9); --add the current samples (which have been resized) to perform superposition whilst avoiding overflow

    -- 2. Take top 8 MSBs (truncating the LSB, divides by 2 to fit cleanly into -127..+127)
    mixed_signed <= sum_9bit(8 downto 1);

    -- 3. Flip MSB to convert 2's complement (-128..+127) to Offset Binary (0..255)
    offset_bin_8b <= (not mixed_signed(7)) & std_logic_vector(mixed_signed(6 downto 0));

    -- 4. Output top 4 MSBs to the 4-bit R-2R ladder DAC
    dac_out <= offset_bin_8b(7 downto 4);


--7-Segment Decoder 
--displays the current selected "keypad" button 
    with keypad_index select
        sev_seg <= "11111001" when "0000", -- 1 (b, c)
               "10100100" when "0001", -- 2 (a, b, g, e, d)
               "10110000" when "0010", -- 3 (a, b, g, c, d)
               "10001000" when "0011", -- A (a, b, c, e, f, g)
               "10011001" when "0100", -- 4 (f, g, b, c)
               "10010010" when "0101", -- 5 (a, f, g, c, d)
               "10000010" when "0110", -- 6 (a, f, e, d, c, g)
               "10000011" when "0111", -- b (f, e, d, c, g)
               "11111000" when "1000", -- 7 (a, b, c)
               "10000000" when "1001", -- 8 (all 7 segments)
               "10010000" when "1010", -- 9 (a, b, c, d, f, g)
               "11000110" when "1011", -- C (a, f, e, d)
               "01111111" when "1100", -- * (decimal point)
               "11000000" when "1101", -- 0 (a, b, c, d, e, f)
               "10001001" when "1110", -- # -> H (b, c, e, f, g)
               "10100001" when "1111", -- d (b, c, d, e, g)
               "11111111" when others; -- all off

end DDS_arc;