library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity keypad_scanner is
	port(
		clk		: in std_logic; --FPGA clock
		clk_en	: out std_logic; --clock enable pulse to run the system at 
		row_out	: out std_logic_vector(3 downto 0); --4 rows to scan through
		col_in	: in std_logic_vector(3 downto 0); --4 columns to read from to determine key pressed
		sev_seg	: out std_logic_vector(7 downto 0) --seven segments + decimal point = 8 bits
	);
end entity;

--system: 
--1: clock enable (slow down the 50 MHz FPGA clock to a slower rate
--2: keypad scan FSM
--3: seven segment display decoder
--4: FSM that ensures the button state is only displayed (held) for 1s

architecture keypad_scanner_arc of keypad_scanner is

--clock enable 
constant MAX_COUNT : integer := 49999; -- Adjust for your board's clock frequency
signal tick_cnt    : integer range 0 to MAX_COUNT := 0;
signal scan_tick   : std_logic := '0';

--keypad scanner FSM
type state_type is (SCAN_R0, SCAN_R1, SCAN_R2, SCAN_R3);
signal current_state : state_type := SCAN_R0;
signal key_index   : std_logic_vector(3 downto 0);

--seven segment display decoder
--matrix grid: 
-- 1 2 3 A
-- 4 5 6 B
-- 7 8 9 C
-- * 0 # D
-- star will be the decimal
--hashtag will be 'H'

begin

	-- STATEMENT REGION (processes and concurrent assignments go here)
	--clock enable process
	process(clk)
	begin
		 if rising_edge(clk) then
			  if tick_cnt = MAX_COUNT then
					tick_cnt  <= 0;
					scan_tick <= '1';  -- High for exactly 1 clock cycle
			  else
					tick_cnt  <= tick_cnt + 1;
					scan_tick <= '0';  -- Low on all other cycles
			  end if;
		 end if;
	end process;
	
	clk_en <= scan_tick;
	
	--keypad scan fsm
	--FPGA pulls up all columns to 1 (in qsf file / pin planner)
	--scans through the rows individually, setting each row to 0
	--reads the column 4 bit bundle to determine at which row/column combination, the button was pressed
	
	--combinational moore ouput to drive the active-low row pin of the 4x4 matrix depending on the current state
	with current_state select
		row_out <=  "ZZZ0" when SCAN_R0,
						"ZZ0Z" when SCAN_R1,
						"Z0ZZ" when SCAN_R2,
						"0ZZZ" when SCAN_R3;
	--mealy FSM that samples col_in and moves to the next row on each clock enable pulse	
	process(clk)
		variable row_bits : std_logic_vector(1 downto 0);
		variable col_bits : std_logic_vector(1 downto 0);
	begin
		if rising_edge(clk) then
			if scan_tick = '1' then
			--determine the 2-bit row index (forms the 2 MSBs of key_index)
				case current_state is
                when SCAN_R0 =>
                    row_bits       := "00";    -- Output for this state
                    current_state <= SCAN_R1; -- Next state on next tick
						  

                when SCAN_R1 =>
                    row_bits       := "01";
                    current_state <= SCAN_R2;

                when SCAN_R2 =>
                    row_bits       := "10";
                    current_state <= SCAN_R3;

                when SCAN_R3 =>
                    row_bits       := "11";
                    current_state <= SCAN_R0;
            end case;
				
				--determine if any column is pulled low, if so, determine the 2-bit col index (forms the two LSBs of key_index)
				if col_in /= "1111" then
					if col_in(0) = '0' then
						col_bits := "00";
					elsif col_in(1) = '0' then
						col_bits := "01";
					elsif col_in(2) = '0' then
						col_bits := "10";
					elsif col_in(3) = '0' then
						col_bits := "11";
					end if;
					
					key_index <= row_bits & col_bits;
				end if;
				
			end if;
		end if;
	end process; 
	
	--seven segment display decoder
	-- Active-low 7-segment decoder: bit order (dp)(g)(f)(e)(d)(c)(b)(a)
	with key_index select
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
		
	
end architecture keypad_scanner_arc;
	
	
