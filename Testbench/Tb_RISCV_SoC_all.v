`timescale 1ns / 1ps

// Testbench: RISC-V tu fetch chuong trinh trong SRAM (sram_init.hex) va test
//   SRAM, GPIO, Interrupt ctrl, Timer, UART, SPI, External, ACCE.
// Chuong trinh ghi ket qua vao DMEM (word 512..527); testbench doc lai de kiem tra.
module tb_core_soc_all;
    parameter CLK_FREQ    = 50000000;
    parameter BAUDRATE    = 1000000;
    parameter C_SCK_RATIO = 50;
    parameter HEX_FILE = "D:/ChuyendeViMach_1/Project_SoC_PD/Testbench/intruction/sram_init_all.hex";
    parameter MAX_CYC  = 50000;

    // 50 MHz
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #10 clk = ~clk;

    //------------------------------------------------------------
    // Tin hieu DUT
    //------------------------------------------------------------
    wire        spi_clk_o, spi_mosi_o, uart_tx_o, intr_o;
    wire [7:0]  spi_cs_o;
    wire [31:0] gpio_output_o, gpio_output_enable_o;

    // External peripheral 3 (AXI4-Lite slave model nam trong testbench)
    reg         ext3_irq_i = 1'b0;
    wire        ext3_cfg_awvalid_o, ext3_cfg_wvalid_o, ext3_cfg_bready_o;
    wire        ext3_cfg_arvalid_o, ext3_cfg_rready_o;
    wire [31:0] ext3_cfg_awaddr_o, ext3_cfg_wdata_o, ext3_cfg_araddr_o;
    wire [3:0]  ext3_cfg_wstrb_o;
    wire        ext3_cfg_awready_i, ext3_cfg_wready_i, ext3_cfg_arready_i;
    reg         ext3_cfg_bvalid_i  = 1'b0;
    reg         ext3_cfg_rvalid_i  = 1'b0;
    reg  [31:0] ext3_cfg_rdata_i   = 32'b0;

    localparam [31:0] GPIO_IN = 32'h1234ABCD;

    // Thiet bi ben ngoai (do testbench dieu khien)
    reg uart_rx_tb   = 1'b1;   // UART: tb phat vao uart_rx_i
    reg spi_miso_tb  = 1'b0;   // SPI : tb (slave) phat vao spi_miso_i

    RISCV_core_SoC
    #(
         .CLK_FREQ    (CLK_FREQ)
        ,.BAUDRATE    (BAUDRATE)
        ,.C_SCK_RATIO (C_SCK_RATIO)
    ) dut (
        .clk                  (clk),
        .rst                  (rst),
        .spi_miso_i           (spi_miso_tb),
        .spi_clk_o            (spi_clk_o),
        .spi_mosi_o           (spi_mosi_o),
        .spi_cs_o             (spi_cs_o),
        .uart_rx_i            (uart_rx_tb),
        .uart_tx_o            (uart_tx_o),
        .gpio_input_i         (GPIO_IN),
        .gpio_output_o        (gpio_output_o),
        .gpio_output_enable_o (gpio_output_enable_o),
        .intr_o               (intr_o),
        .ext3_cfg_awready_i   (ext3_cfg_awready_i),
        .ext3_cfg_wready_i    (ext3_cfg_wready_i),
        .ext3_cfg_bvalid_i    (ext3_cfg_bvalid_i),
        .ext3_cfg_bresp_i     (2'b00),
        .ext3_cfg_arready_i   (ext3_cfg_arready_i),
        .ext3_cfg_rvalid_i    (ext3_cfg_rvalid_i),
        .ext3_cfg_rdata_i     (ext3_cfg_rdata_i),
        .ext3_cfg_rresp_i     (2'b00),
        .ext3_irq_i           (ext3_irq_i),
        .ext3_cfg_awvalid_o   (ext3_cfg_awvalid_o),
        .ext3_cfg_awaddr_o    (ext3_cfg_awaddr_o),
        .ext3_cfg_wvalid_o    (ext3_cfg_wvalid_o),
        .ext3_cfg_wdata_o     (ext3_cfg_wdata_o),
        .ext3_cfg_wstrb_o     (ext3_cfg_wstrb_o),
        .ext3_cfg_bready_o    (ext3_cfg_bready_o),
        .ext3_cfg_arvalid_o   (ext3_cfg_arvalid_o),
        .ext3_cfg_araddr_o    (ext3_cfg_araddr_o),
        .ext3_cfg_rready_o    (ext3_cfg_rready_o)
    );

    // Mang nho ben trong SRAM macro
    `define SRAM_MEM dut.u_core_soc.u_sram.u_sram.mem

    //------------------------------------------------------------
    // Nap chuong trinh vao SRAM khi con reset
    // (tre 1 ns de khong dua nhau voi initial cua macro luc t=0)
    //------------------------------------------------------------
    initial begin
        #1;
        $readmemh(HEX_FILE, `SRAM_MEM);
    end

    //------------------------------------------------------------
    // External peripheral: AXI4-Lite slave don gian (16 thanh ghi 32-bit)
    //------------------------------------------------------------
    reg [31:0] ext_mem [0:15];
    integer    k;
    initial for (k = 0; k < 16; k = k + 1) ext_mem[k] = 32'b0;

    wire ext_wr_go = ext3_cfg_awvalid_o && ext3_cfg_wvalid_o && !ext3_cfg_bvalid_i;
    wire ext_rd_go = ext3_cfg_arvalid_o && !ext3_cfg_rvalid_i;
    assign ext3_cfg_awready_i = ext_wr_go;
    assign ext3_cfg_wready_i  = ext_wr_go;
    assign ext3_cfg_arready_i = ext_rd_go;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            ext3_cfg_bvalid_i <= 1'b0;
            ext3_cfg_rvalid_i <= 1'b0;
        end else begin
            if (ext_wr_go) begin
                ext_mem[ext3_cfg_awaddr_o[5:2]] <= ext3_cfg_wdata_o;
                ext3_cfg_bvalid_i <= 1'b1;
            end else if (ext3_cfg_bvalid_i && ext3_cfg_bready_o)
                ext3_cfg_bvalid_i <= 1'b0;

            if (ext_rd_go) begin
                ext3_cfg_rdata_i  <= ext_mem[ext3_cfg_araddr_o[5:2]];
                ext3_cfg_rvalid_i <= 1'b1;
            end else if (ext3_cfg_rvalid_i && ext3_cfg_rready_o)
                ext3_cfg_rvalid_i <= 1'b0;
        end
    end

    // Xung ngat tu external (IRQ6): sticky trong irq_ctrl nen chi can 1 xung
    initial begin
        #1000;
        ext3_irq_i = 1'b1;
        #20;
        ext3_irq_i = 1'b0;
    end

    //------------------------------------------------------------
    // UART ben ngoai
    //  - giai ma khung 8N1 tren uart_tx_o (kiem tra CPU gui dung byte)
    //  - phat khung 8N1 vao uart_rx_i (0x5A roi 0xC3) de CPU nhan
    //------------------------------------------------------------
    localparam BIT_NS = 1000000000 / BAUDRATE;   // 1 Mbaud -> 1000 ns

    reg [7:0] uart_tx_cap = 8'h00;
    integer   uart_tx_cnt = 0;
    integer   ui;
    always begin
        @(negedge uart_tx_o);                 // start bit
        #(BIT_NS + BIT_NS/2);                 // giua bit data 0
        for (ui = 0; ui < 8; ui = ui + 1) begin
            uart_tx_cap[ui] = uart_tx_o;
            #(BIT_NS);
        end
        uart_tx_cnt = uart_tx_cnt + 1;
    end

    task uart_send;
        input [7:0] b;
        integer j;
        begin
            uart_rx_tb = 1'b0;  #(BIT_NS);    // start
            for (j = 0; j < 8; j = j + 1) begin
                uart_rx_tb = b[j];  #(BIT_NS);
            end
            uart_rx_tb = 1'b1;  #(BIT_NS);    // stop
        end
    endtask

    initial begin
        wait (uart_tx_cnt >= 1);                       // CPU da gui xong 0x55
        uart_send(8'h5A);
        wait (`SRAM_MEM[521] === 32'h0000005A);        // CPU da doc byte 1 (RX 1 o dem)
        uart_send(8'hC3);
    end

    //------------------------------------------------------------
    // SPI slave (mode 0: CPOL=0, CPHA=0, MSB first)
    //  - tra ve 0x3C roi 0x96 tren MISO
    //  - bat byte master gui tren MOSI vao spi_rx_cap
    //------------------------------------------------------------
    reg [7:0] spi_resp   [0:3];
    reg [7:0] spi_rx_cap [0:3];
    reg [7:0] spi_rx_shift = 8'h00;
    integer   spi_idx = 0;
    integer   spi_bit = 0;
    initial begin
        spi_resp[0] = 8'h3C;  spi_resp[1] = 8'h96;
        spi_resp[2] = 8'h00;  spi_resp[3] = 8'h00;
        spi_rx_cap[0] = 8'h00; spi_rx_cap[1] = 8'h00;
        spi_rx_cap[2] = 8'h00; spi_rx_cap[3] = 8'h00;
        spi_miso_tb = spi_resp[0][7];                  // bit 7 san sang truoc xung SCK dau
    end

    always @(posedge spi_clk_o) begin                  // lay mau MOSI
        spi_rx_shift = {spi_rx_shift[6:0], spi_mosi_o};
        spi_bit      = spi_bit + 1;
        if (spi_bit == 8) begin
            if (spi_idx < 4) spi_rx_cap[spi_idx] = spi_rx_shift;
            spi_bit = 0;
            spi_idx = spi_idx + 1;
        end
    end

    always @(negedge spi_clk_o) begin                  // dua bit ke tiep ra MISO
        if (spi_idx < 4) spi_miso_tb = spi_resp[spi_idx][7 - spi_bit];
    end

    //------------------------------------------------------------
    // Monitor
    //------------------------------------------------------------
    reg [31:0] ar_addr_q;
    integer    axi_resp_err = 0;
    integer    spi_clk_edges = 0;
    reg        saw_intr = 1'b0;
    reg        acce_read_seen = 1'b0;

    always @(posedge clk) if (!rst) begin
        if (dut.axi_arvalid && dut.axi_arready) ar_addr_q <= dut.axi_araddr;

        // Ghi: AW/W/B
        if (dut.axi_awvalid && dut.axi_awready)
            $display("[%0t] AW  addr=%08h", $time, dut.axi_awaddr);
        if (dut.axi_wvalid && dut.axi_wready)
            $display("[%0t] W   data=%08h strb=%b", $time, dut.axi_wdata, dut.axi_wstrb);
        if (dut.axi_bvalid && dut.axi_bready && dut.axi_bresp != 2'b00) begin
            $display("[%0t] ERROR: BRESP=%b", $time, dut.axi_bresp);
            axi_resp_err = axi_resp_err + 1;
        end

        // Doc: bo qua fetch lenh trong IMEM (SRAM, word < 512) cho gon
        if (dut.axi_rvalid && dut.axi_rready) begin
            if (ar_addr_q[26:24] != 3'd5 || ar_addr_q[11:2] >= 10'd512)
                $display("[%0t] RD  addr=%08h data=%08h", $time, ar_addr_q, dut.axi_rdata);
            if (dut.axi_rresp != 2'b00) begin
                $display("[%0t] ERROR: RRESP=%b addr=%08h", $time, dut.axi_rresp, ar_addr_q);
                axi_resp_err = axi_resp_err + 1;
            end
            if (ar_addr_q[26:24] == 3'd6) acce_read_seen <= 1'b1;
        end

        if (intr_o) saw_intr <= 1'b1;
    end

    always @(posedge spi_clk_o) if (!rst) spi_clk_edges = spi_clk_edges + 1;

    //------------------------------------------------------------
    // Dieu khien mo phong + kiem tra
    //------------------------------------------------------------
    integer cyc;
    integer errors;

    task check;
        input [255:0] name;
        input [31:0]  got;
        input [31:0]  expected;
        begin
            if (got !== expected) begin
                $display("FAIL: %0s = %h, expected %h", name, got, expected);
                errors = errors + 1;
            end else
                $display("OK  : %0s = %h", name, got);
        end
    endtask

    initial begin
        $dumpfile("tb_core_soc_all.vcd");
        $dumpvars(0, tb_core_soc_all);

        errors = 0;
        repeat (10) @(posedge clk);
        rst = 1'b0;

        // Cho chuong trinh ghi co DONE (word 527 = 0x600D600D)
        cyc = 0;
        while (`SRAM_MEM[527] !== 32'h600D600D && cyc < MAX_CYC) begin
            @(posedge clk);
            cyc = cyc + 1;
        end
        repeat (20) @(posedge clk);

        if (cyc >= MAX_CYC) begin
            $display("TIMEOUT sau %0d chu ky. Ket qua da ghi (word 516..527):", MAX_CYC);
            for (k = 516; k <= 527; k = k + 1)
                $display("  mem[%0d] = %h", k, `SRAM_MEM[k]);
            errors = errors + 1;
        end

        $display("---- SRAM (load/store/add/sub/jal) ----");
        check("SRAM  DMEM[0]      ", `SRAM_MEM[512], 32'd15);
        check("SRAM  DMEM[1]      ", `SRAM_MEM[513], 32'd7);
        check("SRAM  DMEM[2]=15+7 ", `SRAM_MEM[514], 32'd22);
        check("SRAM  DMEM[3]=15-7 ", `SRAM_MEM[515], 32'd8);

        $display("---- GPIO ----");
        check("GPIO  input read   ", `SRAM_MEM[516], GPIO_IN);
        check("GPIO  output pin   ", gpio_output_o,        32'hA5A5A7A0);
        check("GPIO  output enable", gpio_output_enable_o, 32'hFFFF0000);

        $display("---- Timer + Interrupt ----");
        $display("      VAL0 #1 = %0d, VAL0 #2 = %0d", `SRAM_MEM[517], `SRAM_MEM[518]);
        if (`SRAM_MEM[517] < 32'd100) begin
            $display("FAIL: timer VAL0 #1 < CMP0 (100)"); errors = errors + 1;
        end else $display("OK  : timer dem toi CMP0");
        if (`SRAM_MEM[518] <= `SRAM_MEM[517]) begin
            $display("FAIL: timer VAL0 khong tang"); errors = errors + 1;
        end else $display("OK  : timer tiep tuc tang");
        check("INTC  IPR truoc ack", `SRAM_MEM[519], 32'h41);   // bit0 timer, bit6 ext
        check("INTC  IPR sau ack  ", `SRAM_MEM[520], 32'h00);
        check("INTC  intr_o da len", {31'b0, saw_intr}, 32'd1);
        check("INTC  intr_o cuoi  ", {31'b0, intr_o},   32'd0);

        $display("---- UART (tb la thiet bi ben ngoai) ----");
        check("UART  TX giai ma   ", uart_tx_cap, 32'h55);
        check("UART  so khung TX  ", uart_tx_cnt, 32'd1);
        check("UART  RX #1        ", `SRAM_MEM[521], 32'h5A);
        check("UART  RX #2        ", `SRAM_MEM[522], 32'hC3);

        $display("---- SPI (tb la slave) ----");
        check("SPI   DRR #1 (MISO)", `SRAM_MEM[523], 32'h3C);
        check("SPI   DRR #2 (MISO)", `SRAM_MEM[524], 32'h96);
        check("SPI   MOSI bat #1  ", spi_rx_cap[0], 32'hA3);
        check("SPI   MOSI bat #2  ", spi_rx_cap[1], 32'h5E);
        check("SPI   cs pin       ", {24'b0, spi_cs_o}, 32'hFE);
        check("SPI   sck edges    ", spi_clk_edges, 32'd16);

        $display("---- External ----");
        check("EXT   readback     ", `SRAM_MEM[525], 32'hDEADBEEF);
        check("EXT   slave mem[1] ", ext_mem[1],     32'hDEADBEEF);

        $display("---- ACCE (chi kiem tra bus, chua biet register map) ----");
        $display("      ACCE reg0 read = %h", `SRAM_MEM[526]);
        check("ACCE  read xong    ", {31'b0, acce_read_seen}, 32'd1);

        check("AXI   resp errors  ", axi_resp_err, 32'd0);

        if (errors == 0) $display("*** PASS ***");
        else             $display("*** FAIL: %0d loi ***", errors);
        $finish;
    end

endmodule