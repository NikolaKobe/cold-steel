#include "gdextension_interface.h"
#include "game/World.h"
#include "render/Framebuffer.h"
#include "view/Renderer.h"
using namespace cs;
static GDExtensionInterfaceGetProcAddress api;
static GDExtensionClassLibraryPtr lib;
#define FN(T,n) reinterpret_cast<GDExtensionInterface##T>(api(#n))
static void *cls,*parent,*method,*arg,*resize_name;
static void frame(void*,GDExtensionClassInstancePtr,const GDExtensionConstVariantPtr* args,GDExtensionInt count,GDExtensionVariantPtr result,GDExtensionCallError* err){
    if(count!=1){err->error=GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS;return;}
    auto unpack=FN(GetVariantToTypeConstructor,get_variant_to_type_constructor);
    int64_t bits=0;
    unpack(GDEXTENSION_VARIANT_TYPE_INT)(&bits,const_cast<void*>(args[0]));
    static World w;
    static Input input;
    static Framebuffer fb(960,600);
    w.in=&input;
    for(int i=0;i<K_COUNT;i++) input.set(Key(i),(bits>>i)&1);
    input.setMouse((bits>>16)&1023,(bits>>26)&1023,bits&(1<<14));
    if(w.mode==GM_TITLE && input.mouseJustPressed()) input.set(K_SPACE,true);
    for(int i=0;i<((bits>>36)&15);i++){
        worldUpdate(w,FIXED_DT);
        input.beginFrame();
        input.setMouse(input.mouseX(),input.mouseY(),input.mouseDownFlag());
    }
    renderFrame(w,fb);
    renderHud(w,fb);
    alignas(16) char size[64],ret[64];
    int64_t bytes=960*600*4+1;
    FN(GetVariantFromTypeConstructor,get_variant_from_type_constructor)(GDEXTENSION_VARIANT_TYPE_INT)(size,&bytes);
    FN(VariantConstruct,variant_construct)(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY,result,nullptr,0,err);
    const void* params[]={size};
    FN(VariantCall,variant_call)(result,&resize_name,params,1,ret,err);
    auto arr=FN(GetVariantGetInternalPtrFunc,variant_get_ptr_internal_getter)(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY)(result);
    auto out=FN(PackedByteArrayOperatorIndex,packed_byte_array_operator_index)(arr,0);
    for(int i=0;i<960*600;i++){
        auto c=fb.data()[i];
        out[4*i]=c>>16; out[4*i+1]=c>>8; out[4*i+2]=c; out[4*i+3]=255;
    }
    out[bytes-1]=w.mode;
    FN(VariantDestroy,variant_destroy)(ret);
    FN(VariantDestroy,variant_destroy)(size);
}
static void init(void*,GDExtensionInitializationLevel l){
    if(l!=GDEXTENSION_INITIALIZATION_SCENE)return;
    auto name=FN(StringNameNewWithLatin1Chars,string_name_new_with_latin1_chars);
    name(&cls,"CorridorCore",true);name(&parent,"RefCounted",true);
    name(&method,"frame",true);name(&arg,"controls",true);name(&resize_name,"resize",true);
    GDExtensionClassCreationInfo6 info={};
    info.is_exposed=info.is_abstract=true;
    FN(ClassdbRegisterExtensionClass6,classdb_register_extension_class6)(lib,&cls,&parent,&info);
    GDExtensionPropertyInfo a={},r={};
    void* empty=nullptr;
    a.type=GDEXTENSION_VARIANT_TYPE_INT;r.type=GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY;
    a.name=&arg;r.name=a.class_name=r.class_name=a.hint_string=r.hint_string=&empty;
    GDExtensionClassMethodArgumentMetadata meta={};
    GDExtensionClassMethodInfo m={};
    m.name=&method;m.call_func=frame;m.method_flags=33;m.has_return_value=true;
    m.return_value_info=&r;m.argument_count=1;m.arguments_info=&a;m.arguments_metadata=&meta;
    FN(ClassdbRegisterExtensionClassMethod,classdb_register_extension_class_method)(lib,&cls,&m);
}
static void done(void*,GDExtensionInitializationLevel l){
    if(l==GDEXTENSION_INITIALIZATION_SCENE) FN(ClassdbUnregisterExtensionClass,classdb_unregister_extension_class)(lib,&cls);
}
extern "C" __declspec(dllexport) GDExtensionBool corridor_init(GDExtensionInterfaceGetProcAddress p,GDExtensionClassLibraryPtr b,GDExtensionInitialization* i){
    api=p;lib=b;i->initialize=init;i->deinitialize=done;i->minimum_initialization_level=GDEXTENSION_INITIALIZATION_SCENE;return true;
}
