// =============================================================================
// tb_bbframe_isi_filter.sv
//
// Testbench для bbframe_isi_filter (AXIS_WIDTH = 128).
//
// Структура первого слова пакета (128 бит):
//   биты  [7:0]  — байт 0: MATYPE-1
//   биты [15:8]  — байт 1: ISI
//   биты [127:16]— байты 2..15: прочие данные
//
// Маска filter_mask[0:7]: бит N разрешает ISI=N.
//   word = N/32, bit = N%32 → filter_mask[word][bit] = 1
// =============================================================================

`timescale 1ns / 1ps

module tb_bbframe_isi_filter;

// -------------------------------------------------------------------------
// Параметры
// -------------------------------------------------------------------------
localparam int unsigned AXIS_WIDTH = 128;
localparam int KEEP_W = AXIS_WIDTH / 8;
localparam int CLK_HALF_NS = 5;   // 100 МГц

localparam logic [7:0] ISI_ALLOWED = 8'h2A;  // 42 → word=1, bit=10
localparam logic [7:0] ISI_FORBIDDEN = 8'h55;  // 85 → word=2, bit=21

localparam int PKT_WORDS = 4;

// -------------------------------------------------------------------------
// Сигналы
// -------------------------------------------------------------------------
logic clk   = 1'b0;
logic rst_n = 1'b0;

logic [AXIS_WIDTH-1:0] s_tdata  = '0;
logic s_tvalid = 1'b0;
logic s_tlast  = 1'b0;
logic [KEEP_W-1:0] s_tkeep  = '1;
logic s_tready;

logic [AXIS_WIDTH-1:0] m_tdata;
logic m_tvalid;
logic m_tlast;
logic [KEEP_W-1:0] m_tkeep;
logic m_tready = 1'b1;

logic [31:0] filter_mask [0:7];

// -------------------------------------------------------------------------
// DUT
// -------------------------------------------------------------------------
bbframe_isi_filter #(
    .AXIS_WIDTH (AXIS_WIDTH)
) dut (
    .clk            (clk),
    .rst_n          (rst_n),
    .s_axis_tdata   (s_tdata),
    .s_axis_tvalid  (s_tvalid),
    .s_axis_tready  (s_tready),
    .s_axis_tlast   (s_tlast),
    .s_axis_tkeep   (s_tkeep),
    .m_axis_tdata   (m_tdata),
    .m_axis_tvalid  (m_tvalid),
    .m_axis_tready  (m_tready),
    .m_axis_tlast   (m_tlast),
    .m_axis_tkeep   (m_tkeep),
    .filter_mask    (filter_mask)
);


always #CLK_HALF_NS clk = ~clk;

int rx_pkt_count  = 0;
int rx_word_count = 0;

// -------------------------------------------------------------------------
// Вспомогательная функция: собрать первое слово пакета
// -------------------------------------------------------------------------
function automatic logic [127:0] make_header_word(
    input logic [7:0] matype1,
    input logic [7:0] isi
);
    logic [127:0] w;
    int b;
    w[7:0]  = matype1;
    w[15:8] = isi;
    for (b = 2; b < 16; b++)
        w[b*8 +: 8] = 8'(b);   // байт 2 = 0x02, байт 3 = 0x03, ...
    return w;
endfunction

// -------------------------------------------------------------------------
// Задача: выдать одно слово на шину (блокирующие присваивания).
//   Вызывается ПОСЛЕ @(negedge clk), чтобы данные были стабильны
//   к следующему posedge.
// -------------------------------------------------------------------------
task automatic drive_word(
    input logic [AXIS_WIDTH-1:0] data,
    input logic              last
);
    // Ждём спада — выставляем данные в середине такта,
    // чтобы DUT видел их стабильными на posedge
    @(negedge clk);
    s_tdata  = data;
    s_tvalid = 1'b1;
    s_tlast  = last;
    s_tkeep  = '1;
    // Ждём posedge и проверяем tready
    @(posedge clk);
    // Если DUT не готов — ждём ещё циклов (back-pressure)
    while (!s_tready) begin
        @(posedge clk);
    end
endtask

// -------------------------------------------------------------------------
// Задача: отправить весь пакет (PKT_WORDS слов)
// -------------------------------------------------------------------------
task automatic send_packet(
    input logic [AXIS_WIDTH-1:0] words [PKT_WORDS]
);
    int i;
    $display("    [%0t ns] send_packet: начало передачи", $time);
    for (i = 0; i < PKT_WORDS; i++) begin
        drive_word(words[i], (i == PKT_WORDS - 1));
        $display("    [%0t ns] TX слово[%0d] = 0x%032X  tlast=%0b  tready=%0b",
                    $time, i, words[i], s_tlast, s_tready);
    end
    // Снимаем valid после последнего слова
    @(negedge clk);
    s_tvalid = 1'b0;
    s_tlast  = 1'b0;
    s_tdata  = '0;
    $display("    [%0t ns] send_packet: передача завершена", $time);
endtask

// -------------------------------------------------------------------------
// Задача: мониторить выход в течение wait_cycles тактов
// -------------------------------------------------------------------------
task automatic collect_rx(input int wait_cycles);
    int i;
    rx_word_count = 0;
    $display("    [%0t ns] collect_rx: старт наблюдения (%0d тактов)", $time, wait_cycles);
    for (i = 0; i < wait_cycles; i++) begin
        @(posedge clk);
        // Отладочный вывод каждые несколько тактов или при событии
        if (m_tvalid) begin
            $display("    [%0t ns] RX: m_tvalid=1  m_tready=%0b  m_tlast=%0b  ISI=0x%02X",
                        $time, m_tready, m_tlast, m_tdata[15:8]);
        end
        if (m_tvalid && m_tready) begin
            rx_word_count = rx_word_count + 1;
            if (m_tlast) begin
                rx_pkt_count = rx_pkt_count + 1;
                $display("    [%0t ns] RX ПАКЕТ #%0d принят (%0d слов)",
                            $time, rx_pkt_count, rx_word_count);
            end
        end
    end
    $display("    [%0t ns] collect_rx: завершено. rx_word_count=%0d", $time, rx_word_count);
endtask

// -------------------------------------------------------------------------
// Отладка: непрерывный вывод состояния входного интерфейса
// -------------------------------------------------------------------------
// always @(posedge clk) begin
//     if (s_tvalid || s_tready) begin
//         $display("  DBG [%0t ns] s: valid=%0b ready=%0b last=%0b | m: valid=%0b ready=%0b last=%0b",
//                  $time,
//                  s_tvalid, s_tready, s_tlast,
//                  m_tvalid, m_tready, m_tlast);
//     end
// end

// -------------------------------------------------------------------------
// Главный тест
// -------------------------------------------------------------------------
initial begin
    int saved_cnt;

    // --- Маска: все запрещены, разрешаем ISI_ALLOWED = 0x2A ---
    for (int i = 0; i < 8; i++) filter_mask[i] = 32'h0;
    filter_mask[ISI_ALLOWED >> 5] = (32'h1 << (ISI_ALLOWED & 8'h1F));

    $display("[init] filter_mask[0] = 0x%08X", filter_mask[0]);
    $display("[init] filter_mask[1] = 0x%08X (ожидаем 0x00000400)", filter_mask[1]);
    $display("[init] filter_mask[2] = 0x%08X", filter_mask[2]);

    // --- Сброс ---
    rst_n = 1'b0;
    repeat(4) @(posedge clk);
    rst_n = 1'b1;
    repeat(2) @(posedge clk);
    $display("[init] Сброс завершён. Начинаем тесты.\n");

    // ==================================================================
    // ТЕСТ 1: ISI_ALLOWED (0x2A) — пакет должен пройти
    // ==================================================================
    $display("[%0t ns] === Тест 1: ISI=0x%02X (разрешён) ===", $time, ISI_ALLOWED);
    begin
        automatic logic [AXIS_WIDTH-1:0] pkt1 [PKT_WORDS];
        pkt1[0] = make_header_word(8'hB0, ISI_ALLOWED);
        pkt1[1] = 128'hDEAD_BEEF_CAFE_BABE_1234_5678_9ABC_DEF0;
        pkt1[2] = 128'h0102_0304_0506_0708_090A_0B0C_0D0E_0F10;
        pkt1[3] = 128'hFFFF_FFFF_0000_0000_AAAA_BBBB_CCCC_DDDD;

        $display("    pkt1[0] = 0x%032X", pkt1[0]);
        $display("    MATYPE-1=0x%02X ISI=0x%02X", pkt1[0][7:0], pkt1[0][15:8]);

        saved_cnt = rx_pkt_count;
        fork
            send_packet(pkt1);
            collect_rx(PKT_WORDS + 10);
        join

        if (rx_pkt_count > saved_cnt)
            $display("[%0t ns] PASSED: пакет с ISI=0x%02X прошёл фильтр.\n", $time, ISI_ALLOWED);
        else
            $display("[%0t ns] FAILED: пакет с ISI=0x%02X НЕ прошёл фильтр!\n", $time, ISI_ALLOWED);
    end

    // ==================================================================
    // ТЕСТ 2: ISI_FORBIDDEN (0x55) — пакет должен быть отброшен
    // ==================================================================
    $display("[%0t ns] === Тест 2: ISI=0x%02X (запрещён) ===", $time, ISI_FORBIDDEN);
    begin
        automatic logic [AXIS_WIDTH-1:0] pkt2 [PKT_WORDS];
        pkt2[0] = make_header_word(8'hB0, ISI_FORBIDDEN);
        pkt2[1] = 128'h1111_2222_3333_4444_5555_6666_7777_8888;
        pkt2[2] = 128'h9999_AAAA_BBBB_CCCC_DDDD_EEEE_FFFF_0000;
        pkt2[3] = 128'h0A0B_0C0D_0E0F_1011_1213_1415_1617_1819;

        $display("    pkt2[0] = 0x%032X", pkt2[0]);
        $display("    MATYPE-1=0x%02X ISI=0x%02X", pkt2[0][7:0], pkt2[0][15:8]);

        saved_cnt = rx_pkt_count;
        fork
            send_packet(pkt2);
            collect_rx(PKT_WORDS + 10);
        join

        if (rx_pkt_count == saved_cnt)
            $display("[%0t ns] PASSED: пакет с ISI=0x%02X отброшен.\n", $time, ISI_FORBIDDEN);
        else
            $display("[%0t ns] FAILED: пакет с ISI=0x%02X прошёл, хотя запрещён!\n", $time, ISI_FORBIDDEN);
    end

    // ==================================================================
    // ТЕСТ 3: снова ISI_ALLOWED — recovery
    // ==================================================================
    $display("[%0t ns] === Тест 3: ISI=0x%02X (recovery) ===", $time, ISI_ALLOWED);
    begin
        automatic logic [AXIS_WIDTH-1:0] pkt3 [PKT_WORDS];
        pkt3[0] = make_header_word(8'hB0, ISI_ALLOWED);
        pkt3[1] = 128'hABCD_EF01_2345_6789_ABCD_EF01_2345_6789;
        pkt3[2] = 128'hFEDC_BA98_7654_3210_FEDC_BA98_7654_3210;
        pkt3[3] = 128'hDEAD_C0DE_DEAD_C0DE_DEAD_C0DE_DEAD_C0DE;

        saved_cnt = rx_pkt_count;
        fork
            send_packet(pkt3);
            collect_rx(PKT_WORDS + 10);
        join

        if (rx_pkt_count > saved_cnt)
            $display("[%0t ns] PASSED: FSM восстановился корректно.\n", $time);
        else
            $display("[%0t ns] FAILED: FSM не восстановился!\n", $time);
    end

    $display("[%0t ns] === Симуляция завершена. Принято пакетов: %0d ===", $time, rx_pkt_count);
    $finish;
end

// -------------------------------------------------------------------------
// Таймаут
// -------------------------------------------------------------------------
initial begin
    #1000000;
    $display("[TIMEOUT]");
    $finish;
end

endmodule