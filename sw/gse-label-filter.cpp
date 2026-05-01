#include "gse-label-filter.h"

#include <cstring>
#include <iostream>

void GseLabelFilter::SetActive(bool active) {
    active_ = active;
}

bool GseLabelFilter::GetActive() {
    return active_;
}

void GseLabelFilter::SetReservedIsi(uint8_t reserved_isi) {
    reserved_isi_ = reserved_isi;
}

uint8_t GseLabelFilter::GetReservedIsi() {
    return reserved_isi_;
}

void GseLabelFilter::SetMacTerminal(const std::array<uint8_t, 6> &mac) {
    mac_ = mac;
}

std::array<uint8_t, 6> &GseLabelFilter::GetMacTerminal() {
    return mac_;
}

size_t GseLabelFilter::ConvertLabelTypeToSize(GseLabelType label_type) {
    switch (label_type) {
    case GSE_LABEL_TYPE_6BYTE:
        return 6;

    case GSE_LABEL_TYPE_3BYTE:
        return 3;

    default:
        return 0;
    }
}

uint64_t GseLabelFilter::MakeKeyFromLabelFilter(LabelFilter &filter) {
    uint64_t key = htobe64(static_cast<uint64_t>(filter.isi) | static_cast<uint64_t>(filter.upl) << 8);
    auto label_size = ConvertLabelTypeToSize(filter.label_type);
    std::memcpy(&key, filter.label, label_size);
    return key;
}

void GseLabelFilter::AddAllowedTrafic(LabelFilter &filter) {
    allow_traffic_.insert(MakeKeyFromLabelFilter(filter));
}

void GseLabelFilter::ClearAllowedTrafic() {
    allow_traffic_.clear();
}

bool GseLabelFilter::CheckAllowTraffic(LabelFilter &filter) const
{
    if (filter.label == nullptr) {
        // такое поведение не должно происходить, однако для тестирования будет корректней проверять этот указатель
        std::cerr << __func__ << "(): invalid filter label!!!" << std::endl;
        return false;
    }

    if (!active_) {
        return true;
    }

    if (filter.isi == reserved_isi_ && filter.label_type == GSE_LABEL_TYPE_6BYTE) {
        if (std::memcmp(filter.label, mac_.data(), 6) == 0) {
            return true;
        }
    }

    auto key = MakeKeyFromLabelFilter(filter);
    return allow_traffic_.count(key) != 0;
}
