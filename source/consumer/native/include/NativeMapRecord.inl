// The map record (MAPDATA.md) on its way through the game's layout file functions.
// Core hands the record to write next; the writer appends the carrier row that holds it (MapRecordRows.hpp).
// The reader takes the record off the rows and the carrier away before anything spawns, and keeps the
// record for Core by file name.
std::string map_record_;
std::unordered_map<std::string,std::string> read_map_records_;

// A layout file function's statics list (/Script/PropWitchHuntModule.PlaceableStaticToSave rows) by reflection,
// as the rows witchit::map_record::put and take work on.
class MapRows {
    FArrayProperty *list_,*materials_;
    FScriptArrayHelper rows_;
    FStructProperty *asset_,*location_,*scale_;
    FNameProperty* name_;
    FIntProperty* id_;
    static FProperty* member(UStruct* type,const wchar_t* name) {
        auto* p=type?type->FindProperty(FName(name,FNAME_Find)):nullptr;
        if(!p)throw std::runtime_error("layout statics schema differs");
        return p;
    }
    static FScriptArray* address(FFrame& frame,FArrayProperty* list) {
        auto* array=static_cast<FScriptArray*>(list->HasAnyPropertyFlags(CPF_OutParm)?FindOutParamValueAddress(frame,list):list->ContainerPtrToValuePtr<void>(frame.Locals()));
        if(!array)throw std::runtime_error("layout statics address missing");
        return array;
    }
    static FArrayProperty* list(FFrame& frame,const wchar_t* name) {
        auto* p=CastField<FArrayProperty>(property(frame.Node(),name));
        if(!p || !CastField<FStructProperty>(p->GetInner()))throw std::runtime_error("layout statics schema differs");
        return p;
    }
    void* row(int i){return rows_.GetRawPtr(i);}
    FScriptArrayHelper materials(int i){return FScriptArrayHelper(materials_,materials_->ContainerPtrToValuePtr<void>(row(i)));}
    FName& name(int i){return *name_->ContainerPtrToValuePtr<FName>(asset_->ContainerPtrToValuePtr<void>(row(i)));}
    // X, Y, Z of a vector field of row i.
    template<class F> void axes(int i,FStructProperty* vector,F&& each) {
        void* at=vector->ContainerPtrToValuePtr<void>(row(i));
        int k=0;
        for(auto* key:{L"X",L"Y",L"Z"}) {
            auto* p=CastField<FNumericProperty>(member(vector->GetStruct(),key));
            if(!p || !p->IsFloatingPoint())throw std::runtime_error("layout statics vector differs");
            each(k++,p,p->ContainerPtrToValuePtr<void>(at));
        }
    }
public:
    MapRows(FFrame& frame,const wchar_t* name):list_(list(frame,name)),rows_(list_,address(frame,list_)) {
        UStruct* type=CastField<FStructProperty>(list_->GetInner())->GetStruct();
        materials_=CastField<FArrayProperty>(member(type,L"MaterialIndices"));
        asset_=CastField<FStructProperty>(member(type,L"PrimaryAssetId"));
        location_=CastField<FStructProperty>(member(type,L"Location"));
        scale_=CastField<FStructProperty>(member(type,L"Scale"));
        id_=CastField<FIntProperty>(member(type,L"Id"));
        name_=asset_?CastField<FNameProperty>(member(asset_->GetStruct(),L"PrimaryAssetName")):nullptr;
        if(!materials_ || !CastField<FByteProperty>(materials_->GetInner()) || !location_ || !scale_ || !id_ || !name_)
            throw std::runtime_error("layout statics schema differs");
    }
    std::size_t size(){return std::size_t(rows_.Num());}
    std::string bytes(int i) {
        auto b=materials(i);
        return b.Num()?std::string(reinterpret_cast<const char*>(b.GetRawPtr(0)),std::size_t(b.Num())):std::string{};
    }
    void set_bytes(int i,const std::string& value) {
        auto b=materials(i);b.Resize(int(value.size()));
        if(!value.empty())std::memcpy(b.GetRawPtr(0),value.data(),value.size());
    }
    bool carrier(int i) {
        if(name(i)!=FName(witchit::map_record::carrier_class,FNAME_Add))return false;
        bool same=true;
        axes(i,location_,[&](int k,FNumericProperty* p,void* v){same=same && p->GetFloatingPointPropertyValue(v)==witchit::map_record::carrier_location[k];});
        return same;
    }
    void remove(int i){rows_.RemoveValues(i,1);}
    // A carrier row after the game's own (MapRecordRows.hpp: what it is and why), its bytes still empty.
    int append_carrier() {
        const int i=rows_.AddValue();
        name(i)=FName(witchit::map_record::carrier_class,FNAME_Add);
        axes(i,location_,[](int k,FNumericProperty* p,void* v){p->SetFloatingPointPropertyValue(v,witchit::map_record::carrier_location[k]);});
        axes(i,scale_,[](int,FNumericProperty* p,void* v){p->SetFloatingPointPropertyValue(v,1);});
        id_->SetPropertyValue(id_->ContainerPtrToValuePtr<void>(row(i)),witchit::map_record::carrier_id);
        return i;
    }
};
// Writer PRE: the record Core handed over goes onto the carrier row; the game's rows stay as they are.
void write_map_record(FFrame& frame) {
    const auto record=std::exchange(map_record_,std::string{});
    MapRows rows(frame,L"PlaceableStaticsToSave");
    witchit::map_record::put(rows,record);
}
// Reader POST: the record comes off the rows, the carrier goes, and the record waits for Core under the file's name.
void read_map_record(FFrame& frame,const std::string& file) {
    read_map_records_.erase(file);
    MapRows rows(frame,L"PlaceableStaticsToLoad");
    if(auto record=witchit::map_record::take(rows))read_map_records_[file]=*record;
}
static int map_record_lua(const Lua&) {
    witchit::uikit::HostStack s(witchit::uikit::resolve_host_values(UE4SS_LUA_HOST_CAP_SCALARS_V1),UE4SS_LUA_HOST_CAP_SCALARS_V1);
    if(!instance || !IsInGameThreadRaw())throw std::runtime_error("map record: game thread only");
    std::lock_guard lock(instance->mutex_);
    auto op=s.get_string(1);if(!op)throw std::runtime_error("map record: operation required");
    if(*op=="set"){auto bytes=s.get_string(2,16777216);instance->map_record_=bytes.value_or("");s.boolean(true);return 1;}
    if(*op=="take"){
        auto file=s.get_string(2);if(!file)throw std::runtime_error("map record: file required");
        auto found=instance->read_map_records_.find(*file);
        if(found==instance->read_map_records_.end()){s.nil();return 1;}
        s.string(found->second);instance->read_map_records_.erase(found);return 1;
    }
    throw std::runtime_error("map record: unknown operation");
}
