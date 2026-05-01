// =============================================================================
// Модуль:      bbframe_isi_filter.sv
// Описание:    Фильтр BBFRAME по полю ISI (MATYPE-2 = второй байт потока).
//
// При ширине шины AXIS_WIDTH бит первый такт содержит байты [0 .. AXIS_WIDTH/8-1].
// Байт 0 = MATYPE-1, байт 1 = ISI. В случае использования ширины 8 бит
// необходимо добавить буферизацию на один байт для принятия решения об отбросе
// пакета без пропуска первого байта.
//
// Алгоритм (FSM):
//  ST_HEADER - ждём первого слова (содержит MATYPE-1 и ISI).
//              Проверяем ISI по маске. Если разрешён, переход в ST_PASS, если
//              запрещён - ST_DROP.  Если tlast пришёл уже в этом слове
//              возвращаемся в ST_HEADER сразу.
//  ST_PASS - прозрачно пропускаем слова до tlast включительно, затем ST_HEADER.
//  ST_DROP   поглощаем слова до tlast включительно, затем ST_HEADER.
//
// Входы:       s_clk - тактирование
//              s_rst - синхронный сброс
//
//              s_val_flt - сигнал установки фильтрации в BBFRAME по полю ISI:
//                  s_val_flt[0][31:0] - номера с 0 по 31,
//                  s_val_flt[1][31:0] - номера с 32 по 63,
//                  s_val_flt[2][31:0] - номера с 64 по 95,
//                  s_val_flt[3][31:0] - номера с 96 по 127,
//                  s_val_flt[4][31:0] - номера с 128 по 159,
//                  s_val_flt[5][31:0] - номера с 160 по 191,
//                  s_val_flt[6][31:0] - номера с 192 по 223,
//                  s_val_flt[7][31:0] - номера с 224 по 255.
//
//              s_axis_tvalid - валидность входных данных
//              s_axis_tdata - входные данные
//              s_axis_tkeep - валидные байты в данных на вход
//              s_axis_tlast - сигнал конца принимаемого пакета
//
//              m_axis_tready - готовность к приему данных
//
// Выходы:      s_axis_tready - сигнал конца выдаваемого пакета
//
//              m_axis_tvalid - валидность выходных данных
//              m_axis_tdata - выходные данные на выход
//              m_axis_tkeep - валидные байты в данных
//              m_axis_tlast - сигнал конца выдаваемого пакета
//
//------------------------------------------------------------------------------


module bbframe_isi_filter #(
    int unsigned AXIS_WIDTH = 128  // ширина шины данных в битах
) (
    input logic clk,
    input logic rst_n,

    input logic [31:0] filter_mask [0:7],

    input logic [AXIS_WIDTH-1:0] s_axis_tdata,
    input logic s_axis_tvalid,
    output logic s_axis_tready,
    input logic s_axis_tlast,
    input logic [AXIS_WIDTH/8-1:0] s_axis_tkeep,

    output logic [AXIS_WIDTH-1:0] m_axis_tdata,
    output logic m_axis_tvalid,
    input logic m_axis_tready,
    output logic m_axis_tlast,
    output logic [AXIS_WIDTH/8-1:0] m_axis_tkeep
);

typedef enum logic [1:0] {
    ST_HEADER = 2'd0,
    ST_PASS   = 2'd1,
    ST_DROP   = 2'd2
} state_t;

state_t state;

logic [7:0] isi;
assign isi = s_axis_tdata[15:8];

logic isi_ok;
assign isi_ok = filter_mask[ isi[7:5] ][ isi[4:0] ];

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state <= ST_HEADER;
    end else begin
        case (state)

            ST_HEADER: begin
                if (s_axis_tvalid && s_axis_tready) begin
                    if (s_axis_tlast) begin
                        state <= ST_HEADER;     // однословный пакет
                    end else if (isi_ok) begin
                        state <= ST_PASS;
                    end else begin
                        state <= ST_DROP;
                    end
                end
            end

            ST_PASS: begin
                if (s_axis_tvalid && m_axis_tready && s_axis_tlast)
                    state <= ST_HEADER;
            end

            ST_DROP: begin
                if (s_axis_tvalid && s_axis_tready && s_axis_tlast)
                    state <= ST_HEADER;
            end

            default: state <= ST_HEADER;

        endcase
    end
end

always_comb begin
    case (state)
        ST_HEADER: s_axis_tready = 1'b1;
        ST_PASS:   s_axis_tready = m_axis_tready;
        ST_DROP:   s_axis_tready = 1'b1;
        default:   s_axis_tready = 1'b1;
    endcase
end

always_comb begin
    case (state)
        ST_HEADER: begin
            // Первое слово пропускаем только при разрешённом ISI
            m_axis_tvalid = s_axis_tvalid && isi_ok;
            m_axis_tdata  = s_axis_tdata;
            m_axis_tlast  = s_axis_tlast;
            m_axis_tkeep  = s_axis_tkeep;
        end

        ST_PASS: begin
            // Прозрачный проброс
            m_axis_tvalid = s_axis_tvalid;
            m_axis_tdata  = s_axis_tdata;
            m_axis_tlast  = s_axis_tlast;
            m_axis_tkeep  = s_axis_tkeep;
        end

        default: begin
            // ST_DROP — ничего не выдаём
            m_axis_tvalid = 1'b0;
            m_axis_tdata  = '0;
            m_axis_tlast  = 1'b0;
            m_axis_tkeep  = '0;
        end
    endcase
end

endmodule
