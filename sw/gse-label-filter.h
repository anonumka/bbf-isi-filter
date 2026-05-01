#ifndef BBF_GSE_CLASSIFIER_GSE_LABEL_FILTER_H
#define BBF_GSE_CLASSIFIER_GSE_LABEL_FILTER_H

#include <array>
#include <cstdint>
#include <set>

union GseLabel {
    uint8_t no_label[0];
    uint8_t three_bytes_label[3];
    uint8_t six_bytes_label[6];
};

enum GseLabelType : uint8_t {
    GSE_LABEL_TYPE_6BYTE = 0,
    GSE_LABEL_TYPE_3BYTE = 1,
    GSE_LABEL_TYPE_BROADCAST = 2,
    GSE_LABEL_TYPE_REUSE = 3,
};

struct LabelFilter {
    LabelFilter(const uint8_t i, const uint8_t u, GseLabel *l, const GseLabelType t)
        : upl(u), isi(i), label_type(t), label(l) {}

    uint16_t upl;
    uint8_t isi;
    GseLabelType label_type;
    GseLabel *label;
};

class GseLabelFilter {
public:
    void SetActive(bool active);
    bool GetActive();

    void SetReservedIsi(uint8_t reserved_isi);
    uint8_t GetReservedIsi();

    void SetMacTerminal(const std::array<uint8_t, 6> &mac);
    std::array<uint8_t, 6> &GetMacTerminal();

    static size_t ConvertLabelTypeToSize(GseLabelType label_type);
    static uint64_t MakeKeyFromLabelFilter(LabelFilter &filter);

    void AddAllowedTrafic(LabelFilter &filter);
    void ClearAllowedTrafic();
    bool CheckAllowTraffic(LabelFilter &filter) const;

private:
    bool active_ = false;
    uint8_t reserved_isi_ = 0;
    std::array<uint8_t, 6> mac_ {};
    std::set<uint64_t> allow_traffic_;
};

#endif
