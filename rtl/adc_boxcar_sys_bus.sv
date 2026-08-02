module acquisition_sys_bus (
    input  logic               clk_i,
    input  logic               rstn_i,

    input  logic        [31:0] sys_addr,
    input  logic        [31:0] sys_wdata,
    input  logic               sys_wen,
    input  logic               sys_ren,

    output logic        [31:0] sys_rdata,
    output logic               sys_err,
    output logic               sys_ack,

    output logic               enable_o,
    output logic signed [13:0] trigger_level_o,
    output logic        [31:0] delay_count_o,
    output logic        [31:0] window_count_o,
    
    output logic signed [13:0] ramp_vmax_o,
    output logic        [31:0] ramp_period_o,

    input  logic signed [31:0] data_i,
    input  logic               data_valid_i,
    input  logic unsigned [31:0] count_i,

    output logic unsigned [31:0] trigger_count_o,
    input  logic               trigger_long_i,
    input  logic               trigger_i,
    input  logic               armed_i,
    input  logic               window_i,
    input  logic               busy_i
);

    localparam logic [19:0] ADDR_CONTROL       = 20'h00000;
    localparam logic [19:0] ADDR_TRIGGER_LEVEL = 20'h00004;
    localparam logic [19:0] ADDR_DELAY_COUNT   = 20'h00008;
    localparam logic [19:0] ADDR_WINDOW_COUNT  = 20'h0000C;
    localparam logic [19:0] ADDR_STATUS        = 20'h00010;
    localparam logic [19:0] ADDR_DATA          = 20'h00014;
    localparam logic [19:0] ADDR_COUNT          = 20'h00018;
    localparam logic [19:0] ADDR_TRIGGER_COUNT  = 20'h0001C;
    localparam logic [19:0] ADDR_RAMP_PERIOD    = 20'h00020;
    localparam logic [19:0] ADDR_RAMP_VMAX      = 20'h00024;

    logic signed [31:0] data_reg;
    logic unsigned [31:0] count_reg;
    logic unsigned [31:0] trigger_count_reg;
    logic               trigger_long_reg;
    logic               data_ready;

    logic               read_request;
    logic               write_request;

    assign read_request  = sys_ren;
    assign write_request = sys_wen;
    
    //assign trigger_count_o =  trigger_count_reg;

    always_ff @(posedge clk_i) begin
        if (!rstn_i) begin
            enable_o        <= 1'b0;
            trigger_level_o <= '0;
            delay_count_o   <= '0;
            window_count_o  <= '0;
            ramp_period_o   <= '0;
            ramp_vmax_o     <= '0;
            data_reg        <= '0;
            count_reg       <= '0;
            trigger_long_reg <= '0;
            //trigger_count_reg <= 32'd1;
            trigger_count_o  <= '0;
            data_ready      <= 1'b0;
            sys_ack         <= 1'b0;
        end else begin
            sys_ack <= 1'b0;

            if (data_valid_i) begin
                data_reg   <= data_i;
                count_reg  <= count_i;
                data_ready <= 1'b1;
            end

            if (write_request) begin
                sys_ack <= 1'b1;

                case (sys_addr[19:0])

                  ADDR_CONTROL: begin
                    enable_o <= sys_wdata[0];

                    if (sys_wdata[1])
                        data_ready <= 1'b0;
                  end 

                  ADDR_TRIGGER_LEVEL: begin
                    trigger_level_o <= sys_wdata[13:0];
                  end

                  ADDR_DELAY_COUNT: begin
                    delay_count_o <= sys_wdata;
                  end

                  ADDR_WINDOW_COUNT: begin
                    window_count_o <= sys_wdata;
                  end
                  
                  ADDR_TRIGGER_COUNT: begin
                    trigger_count_o  <= sys_wdata;
                  end
                  
                  ADDR_RAMP_PERIOD: begin
                    ramp_period_o  <= sys_wdata;
                  end
                  
                  ADDR_RAMP_VMAX: begin
                    ramp_vmax_o  <= sys_wdata[13:0];
                  end

                 default: begin
                 end

               endcase
            end

            if (read_request) begin
                sys_ack <= 1'b1;
            end
        end
    end

    always_comb begin
        sys_rdata = 32'h0000_0000;
        sys_err   = 1'b0;

        case (sys_addr[19:0])

            ADDR_CONTROL: begin
                sys_rdata[0] = enable_o;
            end

            ADDR_TRIGGER_LEVEL: begin
                sys_rdata = {
                    {18{trigger_level_o[13]}},
                    trigger_level_o
                };
            end

            ADDR_DELAY_COUNT: begin
                sys_rdata = delay_count_o;
            end

            ADDR_WINDOW_COUNT: begin
                sys_rdata = window_count_o;
            end

            ADDR_STATUS: begin
                sys_rdata[0] = data_ready;
                sys_rdata[1] = busy_i;
                sys_rdata[2] = armed_i;
                sys_rdata[3] = trigger_long_i; //can change to trigger_i for debugging.
                sys_rdata[4] = window_i;
            end

            ADDR_DATA: begin
                sys_rdata = data_reg;
            end
            
            ADDR_COUNT: begin
                sys_rdata = count_reg;
            end
            
            ADDR_TRIGGER_COUNT: begin
                sys_rdata <= trigger_count_o;
            end

            ADDR_RAMP_PERIOD: begin
                sys_rdata = ramp_period_o;
            end

            ADDR_RAMP_VMAX: begin
                sys_rdata = { {18{ramp_vmax_o[13]}}, ramp_vmax_o };
            end

            default: begin
                sys_rdata = 32'h0000_0000;
                sys_err   = read_request | write_request;
            end

        endcase
    end

endmodule