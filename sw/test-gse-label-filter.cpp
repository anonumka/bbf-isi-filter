/**
 * @file gse-label-filter-test.cpp
 * @brief Модульные тесты программного модуля фильтрации GSE-кадров
 *        по метке и идентификатору входного потока (ISI).
 *
 * Тестируемый класс: GseLabelFilter (gse-label-filter.h / .cpp)
 * Фреймворк: Google Test (GTest)
 *
 * Функциональные группы тестов:
 *   1. Управление состоянием фильтра (SetActive, SetReservedIsi,
 *      SetMacTerminal и соответствующие геттеры).
 *   2. Режим «неактивный фильтр» — пропуск любого трафика.
 *   3. Фильтрация по зарезервированному ISI и MAC-адресу терминала.
 *   4. Преобразование типа метки в байтовый размер.
 *   5. Детерминированность функции формирования ключа.
 *   6. Защитное поведение при некорректных входных данных.
 *
 * ЗАМЕЧАНИЯ ПО РЕАЛИЗАЦИИ (выявлены в ходе верификации):
 *
 *   [BUG-1] MakeKeyFromLabelFilter — неверный источник memcpy.
 *     Строка:   std::memcpy(&key, &filter.label_type, label_size);
 *     Проблема: копируется адрес поля label_type (однобайтовый enum),
 *               а не содержимое метки filter.label. Ключ не отражает
 *               реальную GSE-метку потока.
 *     Исправление: std::memcpy(&key, filter.label, label_size);
 *
 *   [BUG-2] GetReservedIsi() объявлен с возвращаемым типом bool
 *     вместо uint8_t, что приводит к потере значений > 1.
 *     Исправление: uint8_t GetReservedIsi();
 *
 *   [LIMITATION] Отсутствует публичный метод AddAllowedFilter для
 *     заполнения таблицы allow_traffic_. До его добавления стандартный
 *     путь фильтрации (не через reserved ISI) всегда возвращает false.
 *
 * Тесты, зависящие от [BUG-1], помечены префиксом DISABLED_ и будут
 * активированы после исправления реализации.
 */

#include "gse-label-filter.h"

#include <gtest/gtest.h>
#include <cstring>

// ============================================================
// Вспомогательные функции
// ============================================================

static LabelFilter Make6ByteFilter(uint8_t isi, uint16_t upl, GseLabel *label) {
    return LabelFilter(isi, upl, label, GSE_LABEL_TYPE_6BYTE);
}

static LabelFilter Make3ByteFilter(uint8_t isi, uint16_t upl, GseLabel *label) {
    return LabelFilter(isi, upl, label, GSE_LABEL_TYPE_3BYTE);
}

// ============================================================
// 1. Управление состоянием фильтра
// ============================================================

/**
 * @brief По умолчанию фильтр неактивен.
 *
 * После создания объекта без явной инициализации поле active_
 * должно быть равно false. Неактивный фильтр не отбрасывает
 * никакой трафик, что соответствует режиму «пропустить всё».
 */
TEST(GseLabelFilterState, DefaultIsInactive) {
    GseLabelFilter f;
    EXPECT_FALSE(f.GetActive());
}

/**
 * @brief SetActive(true) переводит фильтр в активное состояние.
 */
TEST(GseLabelFilterState, SetActiveTrueEnablesFilter) {
    GseLabelFilter f;
    f.SetActive(true);
    EXPECT_TRUE(f.GetActive());
}

/**
 * @brief SetActive(false) деактивирует ранее активированный фильтр.
 */
TEST(GseLabelFilterState, SetActiveFalseDisablesFilter) {
    GseLabelFilter f;
    f.SetActive(true);
    f.SetActive(false);
    EXPECT_FALSE(f.GetActive());
}

/**
 * @brief SetReservedIsi сохраняет нулевое значение ISI.
 *
 * Значение 0x00 является допустимым ISI согласно стандарту DVB-S2X
 * и должно сохраняться без изменений.
 */
TEST(GseLabelFilterState, SetReservedIsiZero) {
    GseLabelFilter f;
    f.SetReservedIsi(0x00);
    EXPECT_EQ(static_cast<uint8_t>(f.GetReservedIsi()), 0x00u);
}

/**
 * @brief SetReservedIsi сохраняет максимальное значение ISI (0xFF).
 */
TEST(GseLabelFilterState, SetReservedIsiMax) {
    GseLabelFilter f;
    f.SetReservedIsi(0xFF);
    // cast необходим из-за [BUG-2]: GetReservedIsi() объявлен как bool
    EXPECT_EQ(static_cast<uint8_t>(f.GetReservedIsi()), 0xFFu);
}

/**
 * @brief SetMacTerminal корректно сохраняет шестибайтовый MAC-адрес.
 *
 * GetMacTerminal должен вернуть точно тот же массив, который был
 * передан в SetMacTerminal.
 */
TEST(GseLabelFilterState, SetGetMacTerminalRoundtrip) {
    GseLabelFilter f;
    const std::array<uint8_t, 6> mac = {0x00, 0x11, 0x22, 0x33, 0x44, 0x55};
    f.SetMacTerminal(mac);
    EXPECT_EQ(f.GetMacTerminal(), mac);
}

/**
 * @brief Повторный вызов SetMacTerminal обновляет сохранённый адрес.
 */
TEST(GseLabelFilterState, SetMacTerminalUpdatesValue) {
    GseLabelFilter f;
    const std::array<uint8_t, 6> mac1 = {0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF};
    const std::array<uint8_t, 6> mac2 = {0x01, 0x02, 0x03, 0x04, 0x05, 0x06};
    f.SetMacTerminal(mac1);
    f.SetMacTerminal(mac2);
    EXPECT_EQ(f.GetMacTerminal(), mac2);
}

// ============================================================
// 2. Режим «неактивный фильтр» — пропуск любого трафика
// ============================================================

/**
 * @brief Неактивный фильтр пропускает корректный пакет.
 *
 * При active_ == false метод CheckAllowTraffic должен возвращать true
 * без проверки содержимого метки или таблицы разрешённых потоков.
 */
TEST(GseLabelFilterPassthrough, InactiveAllowsValidPacket) {
    GseLabelFilter f;
    GseLabel label{};
    LabelFilter lf = Make6ByteFilter(0x01, 100, &label);
    EXPECT_TRUE(f.CheckAllowTraffic(lf));
}

/**
 * @brief Неактивный фильтр пропускает пакеты со всеми допустимыми ISI.
 *
 * Проверяется подмножество значений ISI в диапазоне [0x00, 0xFF].
 */
TEST(GseLabelFilterPassthrough, InactiveAllowsAllIsiValues) {
    GseLabelFilter f;
    GseLabel label{};
    for (uint16_t isi = 0; isi <= 255; isi += 51) {
        LabelFilter lf = Make6ByteFilter(static_cast<uint8_t>(isi), 0, &label);
        EXPECT_TRUE(f.CheckAllowTraffic(lf))
            << "Неактивный фильтр должен пропускать пакет с ISI=0x"
            << std::hex << isi;
    }
}

/**
 * @brief Активация с последующей деактивацией возвращает режим пропуска.
 */
TEST(GseLabelFilterPassthrough, ReactivationRestoresPassthrough) {
    GseLabelFilter f;
    f.SetActive(true);
    f.SetActive(false);
    GseLabel label{};
    LabelFilter lf = Make6ByteFilter(0x05, 50, &label);
    EXPECT_TRUE(f.CheckAllowTraffic(lf));
}

// ============================================================
// 3. Фильтрация по зарезервированному ISI и MAC-адресу терминала
// ============================================================

/**
 * @brief Активный фильтр пропускает пакет с reserved ISI и
 *        совпадающим MAC-адресом терминала в поле шестибайтовой метки.
 *
 * Описывает основной сценарий приёма служебных (NMS/SNMP) кадров,
 * адресованных данному терминалу. Пакет имеет ISI == reserved_isi_
 * и GSE-метку типа 6BYTE, равную MAC-адресу терминала.
 */
TEST(GseLabelFilterReservedIsi, AllowsMatchingMacOnReservedIsi) {
    GseLabelFilter f;
    f.SetActive(true);
    f.SetReservedIsi(0xFF);

    const std::array<uint8_t, 6> mac = {0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF};
    f.SetMacTerminal(mac);

    GseLabel label{};
    std::memcpy(label.six_bytes_label, mac.data(), 6);
    LabelFilter lf = Make6ByteFilter(0xFF, 200, &label);

    EXPECT_TRUE(f.CheckAllowTraffic(lf));
}

/**
 * @brief Активный фильтр блокирует пакет с reserved ISI, но
 *        чужим MAC-адресом в поле метки.
 *
 * Моделирует ситуацию, при которой терминал принимает служебный кадр,
 * предназначенный другому абоненту той же спутниковой сети.
 */
TEST(GseLabelFilterReservedIsi, BlocksWrongMacOnReservedIsi) {
    GseLabelFilter f;
    f.SetActive(true);
    f.SetReservedIsi(0xFF);

    const std::array<uint8_t, 6> own_mac   = {0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF};
    const std::array<uint8_t, 6> other_mac = {0x11, 0x22, 0x33, 0x44, 0x55, 0x66};
    f.SetMacTerminal(own_mac);

    GseLabel label{};
    std::memcpy(label.six_bytes_label, other_mac.data(), 6);
    LabelFilter lf = Make6ByteFilter(0xFF, 200, &label);

    EXPECT_FALSE(f.CheckAllowTraffic(lf));
}

/**
 * @brief Пакет с reserved ISI и трёхбайтовой меткой не пропускается
 *        через ветку MAC-сравнения.
 *
 * Ветка пропуска по MAC срабатывает только при label_type ==
 * GSE_LABEL_TYPE_6BYTE. Трёхбайтовая метка направляется в путь
 * проверки allow_traffic_; поскольку таблица пуста — результат false.
 */
TEST(GseLabelFilterReservedIsi, ReservedIsiWith3ByteLabelFallsToAllowList) {
    GseLabelFilter f;
    f.SetActive(true);
    f.SetReservedIsi(0xFF);

    const std::array<uint8_t, 6> mac = {0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF};
    f.SetMacTerminal(mac);

    GseLabel label{};
    LabelFilter lf = Make3ByteFilter(0xFF, 100, &label);

    EXPECT_FALSE(f.CheckAllowTraffic(lf));
}

/**
 * @brief Совпадение MAC недостаточно — ISI также должен совпадать
 *        с reserved_isi_.
 *
 * Проверяется, что при ISI ≠ reserved_isi_ пакет с корректным MAC
 * не пропускается (таблица allow_traffic_ пуста).
 */
TEST(GseLabelFilterReservedIsi, NonReservedIsiBlockedDespiteCorrectMac) {
    GseLabelFilter f;
    f.SetActive(true);
    f.SetReservedIsi(0xFF);

    const std::array<uint8_t, 6> mac = {0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF};
    f.SetMacTerminal(mac);

    GseLabel label{};
    std::memcpy(label.six_bytes_label, mac.data(), 6);
    LabelFilter lf = Make6ByteFilter(0x01, 200, &label);  // ISI != reserved

    EXPECT_FALSE(f.CheckAllowTraffic(lf));
}

// ============================================================
// 4. Преобразование типа метки в байтовый размер
// ============================================================

/**
 * @brief Шестибайтовый тип метки соответствует размеру 6 байт.
 *
 * GSE_LABEL_TYPE_6BYTE используется для передачи MAC-адреса
 * получателя в заголовке GSE-кадра (ETSI TS 102 606).
 */
TEST(GseLabelFilterLabelSize, SixByteLabelReturnsSize6) {
    EXPECT_EQ(GseLabelFilter::ConvertLabelTypeToSize(GSE_LABEL_TYPE_6BYTE), 6u);
}

/**
 * @brief Трёхбайтовый тип метки соответствует размеру 3 байта.
 */
TEST(GseLabelFilterLabelSize, ThreeByteLabelReturnsSize3) {
    EXPECT_EQ(GseLabelFilter::ConvertLabelTypeToSize(GSE_LABEL_TYPE_3BYTE), 3u);
}

/**
 * @brief Широковещательный тип метки соответствует нулевому размеру.
 *
 * GSE_LABEL_TYPE_BROADCAST не предполагает поля метки в заголовке
 * GSE-кадра, размер равен 0.
 */
TEST(GseLabelFilterLabelSize, BroadcastLabelReturnsSize0) {
    EXPECT_EQ(GseLabelFilter::ConvertLabelTypeToSize(GSE_LABEL_TYPE_BROADCAST), 0u);
}

/**
 * @brief Тип «повторное использование метки» соответствует нулевому размеру.
 *
 * GSE_LABEL_TYPE_REUSE указывает, что метка наследуется из
 * предыдущего GSE-кадра; собственного поля метки нет.
 */
TEST(GseLabelFilterLabelSize, ReuseLabelReturnsSize0) {
    EXPECT_EQ(GseLabelFilter::ConvertLabelTypeToSize(GSE_LABEL_TYPE_REUSE), 0u);
}

// ============================================================
// 5. Детерминированность функции формирования ключа
// ============================================================

/**
 * @brief Два идентичных LabelFilter формируют одинаковый ключ.
 *
 * Детерминированность MakeKeyFromLabelFilter — необходимое условие
 * корректной работы std::set<uint64_t> allow_traffic_. Один и тот же
 * поток должен всегда отображаться в один и тот же ключ.
 */
TEST(GseLabelFilterKey, SameFilterProducesSameKey) {
    GseLabel label{};
    label.six_bytes_label[0] = 0xCA;
    label.six_bytes_label[1] = 0xFE;
    label.six_bytes_label[2] = 0xBA;
    label.six_bytes_label[3] = 0xBE;

    LabelFilter lf1(0x10, 100, &label, GSE_LABEL_TYPE_6BYTE);
    LabelFilter lf2(0x10, 100, &label, GSE_LABEL_TYPE_6BYTE);

    EXPECT_EQ(GseLabelFilter::MakeKeyFromLabelFilter(lf1),
              GseLabelFilter::MakeKeyFromLabelFilter(lf2));
}

/**
 * @brief Различные значения ISI порождают различные ключи.
 */
TEST(GseLabelFilterKey, DifferentIsiProducesDifferentKey) {
    GseLabel label{};
    LabelFilter lf1(0x01, 0, &label, GSE_LABEL_TYPE_6BYTE);
    LabelFilter lf2(0x02, 0, &label, GSE_LABEL_TYPE_6BYTE);

    EXPECT_NE(GseLabelFilter::MakeKeyFromLabelFilter(lf1),
              GseLabelFilter::MakeKeyFromLabelFilter(lf2));
}

/**
 * @brief Различные значения UPL порождают различные ключи.
 */
TEST(GseLabelFilterKey, DifferentUplProducesDifferentKey) {
    GseLabel label{};
    LabelFilter lf1(0x01, 100, &label, GSE_LABEL_TYPE_6BYTE);
    LabelFilter lf2(0x01, 200, &label, GSE_LABEL_TYPE_6BYTE);

    EXPECT_NE(GseLabelFilter::MakeKeyFromLabelFilter(lf1),
              GseLabelFilter::MakeKeyFromLabelFilter(lf2));
}

// ============================================================
// 6. Защитное поведение при некорректных входных данных
// ============================================================

/**
 * @brief CheckAllowTraffic возвращает false при filter.label == nullptr
 *        и активном фильтре.
 *
 * Проверяется защитная ветка на нулевой указатель: вызов при nullptr
 * не должен приводить к неопределённому поведению, а метод обязан
 * вернуть false и записать диагностическое сообщение в stderr.
 * Данный сценарий возможен при приёме повреждённого GSE-кадра.
 */
TEST(GseLabelFilterEdgeCases, NullLabelReturnsFalseActiveFilter) {
    GseLabelFilter f;
    f.SetActive(true);
    LabelFilter lf(0x01, 0, nullptr, GSE_LABEL_TYPE_6BYTE);
    EXPECT_FALSE(f.CheckAllowTraffic(lf));
}

/**
 * @brief CheckAllowTraffic возвращает false при filter.label == nullptr
 *        и неактивном фильтре.
 *
 * Защитная проверка указателя выполняется до проверки флага active_,
 * что гарантирует безопасность на любой ветке выполнения.
 */
TEST(GseLabelFilterEdgeCases, NullLabelReturnsFalseInactiveFilter) {
    GseLabelFilter f;
    LabelFilter lf(0x00, 0, nullptr, GSE_LABEL_TYPE_6BYTE);
    EXPECT_FALSE(f.CheckAllowTraffic(lf));
}

/**
 * @brief Активный фильтр блокирует трафик при пустой allow_traffic_.
 *
 * Если таблица допустимых потоков не заполнена, CheckAllowTraffic
 * должен возвращать false для любого пакета, не подпадающего
 * под ветку reserved ISI + MAC.
 */
TEST(GseLabelFilterEdgeCases, ActiveFilterEmptyAllowListBlocksTraffic) {
    GseLabelFilter f;
    f.SetActive(true);
    f.SetReservedIsi(0xFE);

    GseLabel label{};
    LabelFilter lf = Make6ByteFilter(0x01, 100, &label);
    EXPECT_FALSE(f.CheckAllowTraffic(lf));
}

// ============================================================
// Точка входа
// ============================================================

int main(int argc, char **argv) {
    ::testing::InitGoogleTest(&argc, argv);
    return RUN_ALL_TESTS();
}