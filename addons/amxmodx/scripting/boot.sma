#include <amxmodx>
#include <amxmisc>
#include <fakemeta>
#include <cstrike>
#include <hamsandwich>

#define PAIRS 97
PERSON(p){ return (p-1)%32+1; }
lane(p){ return (p-1)/32; }
new const letters[][]={"A","B","C"}
new const sizeName[][]={"","双人","三人","四人"}
#define SEARCH_LIMIT 2048
#define DROP 18.0



enum { NONE, SETUP, READY, RUNNING, LIFT, FLYING, RETURNING, BLOCKED, COUNTDOWN, RECONTACT }
new const labels[][]={"Off","Spawn","Ready","Run","Jump","Air","Reset","Blocked","Get ready","Recontact"}
new bot[PAIRS], owner[PAIRS], phase[PAIRS], taps[PAIRS], speed[PAIRS], attempts[PAIRS]
new bool:pressed[PAIRS], bool:placed[PAIRS]
new Float:home[PAIRS][3], Float:heading[PAIRS], Float:dir[PAIRS][3]
new Float:edge[PAIRS], Float:target[PAIRS], Float:takeoff[PAIRS], Float:deadline[PAIRS]
new Float:lastTap[PAIRS], Float:lastMove[PAIRS], Float:retry[PAIRS], Float:nextCreate[PAIRS]
// Slots 1..32 are A, 33..64 are B, 65..96 are C. Only PERSON(slot) is a player index.
enum { NORMAL, WALLJUMP, DUCKBUG, HEADBOOST }
new const jumpName[][]={"正常跳","顶墙跳","DuckBug","顶头跳"}
enum { LAYOUT_STACK, LAYOUT_ROW, LAYOUT_LINE, LAYOUT_SINGLE }
new const layoutName[][]={"垂直叠人","横排独立","前后独立","单独调整"}
new jumpKind[PAIRS],layout[33],spacing[33],dbHeight[PAIRS],jumpParent[33]
new bool:dbReleased[PAIRS],bool:rider[PAIRS],bool:monitor[33],bool:wasDucking[33]
new bool:wall[PAIRS],partners[33],focus[33],bool:coarse[33],bool:mirror[33]
new distance10[PAIRS],delay10[33],gap10[PAIRS],reset10[33],wallReset10[33],window10[33],theme[33],corner[33],detail[33]
new Float:prep[PAIRS],Float:jumpSpeed[PAIRS],Float:airStart[PAIRS],Float:duration[PAIRS]
new Float:saved[PAIRS][3], Float:savedYaw[PAIRS]
new limit, admins, syncHud, maxp

// GoldSrc standing player hull = 32 x 32 x 72. Keep each layer separate by 0.5 u,
// then let normal player movement settle the actual head contact.
enum { STACK_IDLE, STACK_PLACE, STACK_SETTLE, STACK_ACTIVE, STACK_COOLDOWN, STACK_ARMED }
new stackCount[33],stackPhase[33],Float:stackDue[33],Float:stackWarn[33],Float:stackEnd[33]
new bool:needsTop[33],bool:followPlayerJump[33],bool:jumpHeld[33],stackOrder[33],stackGap10[33]
// Multi-jump targets and confirmed engine takeoffs for this relay.
new jumpLimit[PAIRS],stackDone[PAIRS],again10[PAIRS],catch10[PAIRS]
new Float:contactSince[PAIRS],Float:firstTakeoff[PAIRS]
new const stackOrders[][]={"底层先跳","上层先跳"}
public plugin_init(){
    register_plugin("HNS Boot Trainer","0.1 Beta","Boot Training")
    register_menucmd(register_menuid("BootTraining26"),1023,"choose")
    register_clcmd("boot_group","groupCmd")
    register_clcmd("boot","openMenu")
    register_clcmd("say /boot","openMenu")
    register_clcmd("say_team /boot","openMenu")
    register_clcmd("say boot","openMenu")
    register_clcmd("boot_jump","start")
    register_clcmd("boot_reset","resetCmd")
    register_clcmd("boot_del","delCmd")
    register_forward(FM_CmdStart,"inputCmd")
    register_forward(FM_StartFrame,"frame")
    register_event("HLTV","roundStart","a","1=0","2=0")
    limit=register_cvar("boot_limit","4")
    admins=register_cvar("boot_admin","0")
    syncHud=CreateHudSyncObj()
    maxp=get_maxplayers()
    set_task(1.0,"refreshModels",502,_,_,"b")
    set_task(0.10,"display",501,_,_,"b")
}
defaults(id){
    for(new k=id;k<=id+64;k+=32){
        speed[k]=250
        distance10[k]=200
        jumpKind[k]=NORMAL
        dbHeight[k]=15
        wall[k]=false
        resetRepeat(k)
    }
    spacing[id]=56
    layout[id]=LAYOUT_STACK
    stackOrder[id]=1
    followPlayerJump[id]=false
    stackGap10[id]=1
    needsTop[id]=false
    monitor[id]=wasDucking[id]=false
    resetTimes(id)
    theme[id]=corner[id]=0
    detail[id]=2
    mirror[id]=true
}
public client_putinserver(id){
    defaults(id)
    partners[id]=1
    stackCount[id]=0
    stackPhase[id]=STACK_IDLE
    stackWarn[id]=0.0
    jumpHeld[id]=false
    focus[id]=0
    coarse[id]=false
    for(new k=id;k<=id+64;k+=32){
        taps[k]=attempts[k]=stackDone[k]=0
        nextCreate[k]=takeoff[k]=duration[k]=jumpSpeed[k]=0.0
        pressed[k]=placed[k]=false
    }
}
public client_disconnected(id){
    if(owner[id]){
        new p=owner[id]
        owner[id]=0
        bot[p]=0
        phase[p]=NONE
    }
    removeBot(id)
    removeBot(id+32)
    removeBot(id+64)
    stackCount[id]=0
}
public plugin_end(){
    for(new p=1;p<PAIRS;p++) if(bot[p]) removeBot(p)
}
removeBot(p){
    new b=bot[p]
    if(!b) return
    bot[p]=phase[p]=taps[p]=0
    owner[b]=0
    if(is_user_connected(b) && is_user_bot(b) && get_user_userid(b)>0)
        server_cmd("kick #%d",get_user_userid(b))
}
public roundStart(){
    for(new id=1;id<=maxp;id++) if(stackCount[id]>1) stackReset(id,get_gametime()+0.65)
    for(new p=1;p<PAIRS;p++) if(bot[p]){
        phase[p]=SETUP
        deadline[p]=get_gametime()+0.65
        taps[p]=0
    }
}
bool:allowed(p){
    if(!is_user_connected(p) || is_user_bot(p)) return false
    if(get_pcvar_num(admins) && !(get_user_flags(p)&ADMIN_KICK)){
        client_print(PERSON(p),print_chat,"[BOOT] Admin only.")
        return false
    }
    return true
}
enum { MAIN, POINT, OPTIONS, ACTION, CLOCKS, PANEL, TOOLS, EDITOR, SIZESEL, KIND, RELAY, REPEAT }
new const pages[][]={"训练","放置陪练","训练设置","跳跃动作","计时","HUD 显示","陪练管理","数值微调","训练人数","选择跳法","叠人接力","二次起跳"}
new const styles[][]={"冰蓝","薄荷","琥珀","紫罗兰"}
new const places[][]={"右上偏中","左上","上方居中","右下"}
new const views[][]={"关闭","精简","详细"}
new const fields[][]={"起跳距离","助跑速度","启动等待","普通复位","双击间隔","额外等待","松蹲高度","队形间距","顶墙复位","层间等待","接触后等待","再接触超时"}
new const low[]={10,100,0,5,2,0,1,48,0,1,0,5},high[]={1000,250,100,100,8,30,80,128,30,20,20,50}
new const standard[]={200,250,3,30,4,0,15,56,1,1,0,20}
new pageOf[33],editing[33],activeKeys[33]
slot(id){ return id+focus[id]*32; }
bool:busy(id){
    for(new k=id;k<=id+64;k+=32)
        if(bot[k] && phase[k]!=READY && phase[k]!=BLOCKED) return true
    return false
}
public openMenu(id){
    if(allowed(id)) showPage(id,MAIN)
    return PLUGIN_HANDLED
}
resetRepeat(p){
    // A is the base. B (and C in a four-person group) can jump twice.
    jumpLimit[p]=lane(p)?2:1
    again10[p]=0
    catch10[p]=20
}
resetTimes(id){
    delay10[id]=3
    for(new k=id;k<=id+64;k+=32){
        gap10[k]=0
        again10[k]=0
        catch10[k]=20
    }
    reset10[id]=30
    wallReset10[id]=1
    stackGap10[id]=1
    window10[id]=4
}
readValue(id,f){
    switch(f){
        case 0: return distance10[slot(id)]
        case 1: return speed[slot(id)]
        case 2: return delay10[id]
        case 3: return reset10[id]
        case 4: return window10[id]
        case 6: return dbHeight[slot(id)]
        case 7: return spacing[id]
        case 8: return wallReset10[id]
        case 9: return stackGap10[id]
        case 10: return again10[slot(id)]
        case 11: return catch10[slot(id)]
    }
    return gap10[slot(id)]
}
setValue(id,f,value){
    value=clamp(value,low[f],high[f])
    switch(f){
        case 0: distance10[slot(id)]=value
        case 1: speed[slot(id)]=value
        case 2: delay10[id]=value
        case 3: reset10[id]=value
        case 4: window10[id]=value
        case 5: gap10[slot(id)]=value
        case 6: dbHeight[slot(id)]=value
        case 7: spacing[id]=value
        case 8: wallReset10[id]=value
        case 9: stackGap10[id]=value
        case 10: again10[slot(id)]=value
        case 11: catch10[slot(id)]=value
    }
}
formatValue(f,value,s[],n){
    if(f==7) formatex(s,n,"%d u",value)
    else if(f==0 || f==6) formatex(s,n,"%.1f u",value*0.1)
    else if(f==1) formatex(s,n,"%d u/s",value)
    else formatex(s,n,"%.1f 秒",value*0.1)
}
parentOf(id,page){
    switch(page){
        case KIND: return jumpParent[id]
        case EDITOR:{
            if(editing[id]>=10) return REPEAT
            return (editing[id]==9 || (editing[id]==5 && partners[id]>1 && layout[id]==LAYOUT_STACK))?RELAY:(editing[id]==7?OPTIONS:((editing[id]<2 || editing[id]==5 || editing[id]==6)?ACTION:CLOCKS))
        }
        case REPEAT: return RELAY
        case ACTION,CLOCKS,PANEL,SIZESEL,RELAY: return OPTIONS
    }
    return MAIN
}
// The engine displays one menu at a time per player. Build each menu synchronously.
new board[512],used,keys
line(const fmt[],any:...){
    new tmp[192]
    vformat(tmp,charsmax(tmp),fmt,2)
    used+=formatex(board[used],charsmax(board)-used,"%s^n",tmp)
}
row(number,const title[],const value[]=""){
    keys|=1<<(number-1)
    line("\y%d.  \w%s    \y%s",number,title,value)
}
fieldRow(id,number,f){
    new v[32]
    formatValue(f,readValue(id,f),v,charsmax(v))
    row(number,fields[f],v)
}
showPage(id,page){
    new p=slot(id),f=editing[id]
    pageOf[id]=page
    used=0
    keys=MENU_KEY_0
    line("\yBOOT    \d/    \w%s",pages[page])
    if(page==MAIN){
        new total=(bot[id]?1:0)+(bot[id+32]?1:0)+(bot[id+64]?1:0)
        line("\d%s训练    陪练 %d/%d    等待 %.1f 秒",sizeName[partners[id]],total,partners[id],delay10[id]*0.1)
    }else if(page==POINT || page==ACTION || page==TOOLS || page==KIND || page==RELAY || page==REPEAT || (page==EDITOR && (f<2 || f==5 || f==6 || f>=10))){
        line("\d陪练 %s    %s",letters[focus[id]],bot[p]?"已放置":"未放置")
    }
    line("")
    switch(page){
        case MAIN:{
            row(1,"放置陪练")
            row(2,"开始训练","E + E")
            row(3,"全员复位")
            line("")
            row(4,"训练设置")
            row(5,"陪练管理")
        }
        case POINT:{
            row(1,"记录脚下",placed[p]?"已记录":"")
            if(partners[id]>1 && layout[id]==LAYOUT_STACK) row(2,"叠人接力")
            else row(2,"切换跳法",jumpName[jumpKind[p]])
            new quantity[24]
            formatex(quantity,charsmax(quantity),"%d 名",layout[id]==LAYOUT_SINGLE?1:partners[id])
            row(3,"记录点生成",quantity)
            row(4,"准星生成",quantity)
            if(bot[p] && !isStackSlot(p)){
                line("")
                row(5,"更新朝向")
                if(!wall[p]) row(6,"检测边缘")
            }
            if(partners[id]>1) row(7,"放置方式",layoutName[layout[id]])
        }
        case KIND:{
            for(new i=0;i<4;i++) row(i+1,jumpName[i],jumpKind[p]==i?"当前":"")
            line("")
            if(partners[id]>1) row(5,"应用当前跳法到全组")
            line("\d顶头跳含薄板传送辅助")
        }
        case OPTIONS:{
            row(1,"训练人数",sizeName[partners[id]])
            row(2,"跳跃动作")
            row(3,"计时设置")
            row(4,"HUD 显示",views[detail[id]])
            row(5,"DuckBug 松蹲提示",monitor[id]?"开":"关")
            if(partners[id]>1){
                if(layout[id]!=LAYOUT_STACK) fieldRow(id,6,7)
                row(7,"叠人接力")
            }
        }
        case SIZESEL:{
            row(1,"双人跳","你 + A")
            row(2,"三人跳","B 站在 A 头上")
            row(3,"四人跳","C / B / A 叠人")
            line("^n\d减少人数会移除多余陪练，保留点位")
        }
        case ACTION:{
            row(1,"切换跳法",jumpName[jumpKind[p]])
            fieldRow(id,2,5)
            if(!wall[p]){
                fieldRow(id,3,0)
                fieldRow(id,4,1)
                line("")
                row(5,"恢复距离与速度")
                if(jumpKind[p]==DUCKBUG) fieldRow(id,6,6)
            }else if(jumpKind[p]==HEADBOOST) line("^n\d站在陪练头上，面向薄板下方")
            else line("^n\d等待结束后原地跳一次")
        }
        case RELAY:{
            row(1,"接力顺序",stackOrders[stackOrder[id]])
            fieldRow(id,2,9)
            row(3,"顶层站位检查",needsTop[id]?"开":"关")
            row(4,"触发方式",followPlayerJump[id]?"跟随我跳":"双击启动")
            fieldRow(id,5,5)
            row(6,"恢复接力默认")
            row(7,"二次起跳设置")
        }
        case REPEAT:{
            row(1,"本层跳跃次数",jumpLimit[p]==2?"二次":"一次")
            fieldRow(id,2,10)
            fieldRow(id,3,11)
            line("")
            row(4,"恢复本层默认")
            line("\d第二跳仅在重新接触支撑后触发")
        }
        case CLOCKS:{
            for(new i=2;i<=4;i++) fieldRow(id,i-1,i)
            fieldRow(id,4,8)
            line("")
            row(5,"重置全部计时")
        }
        case EDITOR:{
            new v[32],step[32],base[32]
            formatValue(f,readValue(id,f),v,charsmax(v))
            formatValue(f,coarse[id]?10:1,step,charsmax(step))
            formatValue(f,standard[f],base,charsmax(base))
            line("\w%s    \y%s^n",fields[f],v)
            row(1,"减少",step)
            row(2,"增加",step)
            line("")
            row(3,"恢复默认",base)
            row(4,"调节步长",coarse[id]?"粗调":"微调")
        }
        case PANEL:{
            row(1,"显示内容",views[detail[id]])
            row(2,"配色",styles[theme[id]])
            row(3,"位置",places[corner[id]])
            line("")
            row(4,"恢复默认显示")
        }
        case TOOLS:{
            row(1,"跟随皮肤",mirror[id]?"开":"关")
            row(2,"刷新皮肤")
            row(3,"清零统计")
            row(4,"恢复训练参数")
            if(bot[id+64] || bot[id+32] || bot[id]){
                line("")
                if(bot[p]) row(5,"\r移除当前陪练",letters[focus[id]])
                if(partners[id]>1) row(6,"\r移除全部陪练")
            }
        }
    }
    line("")
    if(partners[id]>1 && (page==POINT || page==ACTION || page==TOOLS || page==RELAY || page==REPEAT))
        row(8,"切换陪练",letters[(focus[id]+1)%partners[id]])
    if(page!=MAIN){
        keys|=MENU_KEY_9
        line("\y9.  \w返回    \d%s",pages[parentOf(id,page)])
    }
    line("\y0.  \d关闭")
    activeKeys[id]=keys
    show_menu(id,keys,board,-1,"BootTraining26")
}
public choose(id,key){
    if(!allowed(id) || key<0 || key>9 || !(activeKeys[id] & (1<<key))) return PLUGIN_HANDLED
    activeKeys[id]=0
    if(key==9) return PLUGIN_HANDLED
    new page=pageOf[id],p=slot(id),n=key+1
    if(n==9){ showPage(id,parentOf(id,page)); return PLUGIN_HANDLED; }
    if(n==8 && partners[id]>1){
        focus[id]=(focus[id]+1)%partners[id]
        showPage(id,page)
        return PLUGIN_HANDLED
    }
    if(busy(id) && (page==POINT || page==ACTION || page==KIND || page==EDITOR || page==SIZESEL || page==RELAY || page==REPEAT || (page==CLOCKS && n==5) || (page==TOOLS && n<=4))){
        client_print(id,print_chat,"[BOOT] Reset first (main menu 3).")
        showPage(id,MAIN)
        return PLUGIN_HANDLED
    }
    switch(page){
        case MAIN:{
            switch(n){
                case 1: page=POINT
                case 2:{ start(id); return PLUGIN_HANDLED; }
                case 3:{ resetCmd(id); return PLUGIN_HANDLED; }
                case 4: page=OPTIONS
                case 5: page=TOOLS
            }
        }
        case POINT:{
            if(n==2){
                if(partners[id]>1 && layout[id]==LAYOUT_STACK) page=RELAY
                else{ jumpParent[id]=POINT; page=KIND; }
            }
            else if(n==7) layout[id]=(layout[id]+1)%4
            else if(placeBot(id,p,n)) return PLUGIN_HANDLED
        }
        case OPTIONS:{
            switch(n){
                case 1: page=SIZESEL
                case 2: page=partners[id]>1 && layout[id]==LAYOUT_STACK?RELAY:ACTION
                case 3: page=CLOCKS
                case 4: page=PANEL
                case 5:{ monitor[id]=!monitor[id]; wasDucking[id]=false; }
                case 6:{ editing[id]=7; coarse[id]=false; page=EDITOR; }
                case 7: page=RELAY
            }
        }
        case KIND:{
            if(n==5){
                for(new i=0;i<partners[id];i++){
                    new k=id+i*32
                    jumpKind[k]=jumpKind[p]
                    wall[k]=wall[p]
                }
            }else{
                jumpKind[p]=n-1
                wall[p]=n==2 || n==4
            }
            page=jumpParent[id]
        }
        case SIZESEL:{
            layout[id]=LAYOUT_STACK
            for(new i=n;i<partners[id];i++) removeBot(id+i*32)
            if(stackCount[id]>n){
                stackCount[id]=n>1?n:0
                if(stackCount[id]>1) stackReset(id,get_gametime()+0.1)
                else if(bot[id]) returnHome(id)
            }
            partners[id]=n
            if(focus[id]>=n) focus[id]=0
            taps[id]=0
            page=OPTIONS
        }
        case ACTION:{
            if(n==1){ jumpParent[id]=ACTION; page=KIND; }
            else if(n==6){ editing[id]=6; coarse[id]=false; page=EDITOR; }
            else if(n==5){ distance10[p]=200; speed[p]=250; }
            else{ editing[id]=n==2?5:n-3; coarse[id]=false; page=EDITOR; }
        }
        case RELAY:{
            if(n==1) stackOrder[id]=(stackOrder[id]+1)%2
            else if(n==2){ editing[id]=9; coarse[id]=false; page=EDITOR; }
            else if(n==3) needsTop[id]=!needsTop[id]
            else if(n==4) followPlayerJump[id]=!followPlayerJump[id]
            else if(n==5){ editing[id]=5; coarse[id]=false; page=EDITOR; }
            else if(n==6){
                stackOrder[id]=1; stackGap10[id]=1; needsTop[id]=false; followPlayerJump[id]=false;
                for(new k=id;k<=id+64;k+=32){ gap10[k]=0; resetRepeat(k); }
            }
            else if(n==7) page=REPEAT
        }
        case REPEAT:{
            if(n==1) jumpLimit[p]=3-jumpLimit[p]
            else if(n==4) resetRepeat(p)
            else{ editing[id]=n==2?10:11; coarse[id]=false; page=EDITOR; }
        }
        case CLOCKS:{
            if(n==5) resetTimes(id)
            else{ editing[id]=n==4?8:n+1; coarse[id]=false; page=EDITOR; }
        }
        case EDITOR:{
            new f=editing[id],delta=coarse[id]?10:1
            if(n==4) coarse[id]=!coarse[id]
            else if(n==3) setValue(id,f,standard[f])
            else setValue(id,f,readValue(id,f)+(n==1?-delta:delta))
        }
        case PANEL:{
            switch(n){
                case 1: detail[id]=(detail[id]+1)%3
                case 2: theme[id]=(theme[id]+1)%4
                case 3: corner[id]=(corner[id]+1)%4
                case 4:{ detail[id]=2; theme[id]=corner[id]=0; }
            }
            ClearSyncHud(id,syncHud)
        }
        case TOOLS:{
            if(n==1) mirror[id]=!mirror[id]
            if(n==4) defaults(id)
            if(n==5) removeBot(p)
            for(new k=id;k<=id+64;k+=32){
                if(n==3){ attempts[k]=0; if(!busy(id)) stackDone[k]=0; takeoff[k]=duration[k]=jumpSpeed[k]=0.0; }
                if(n==6) removeBot(k)
                if(n==1 || n==2 || n==4) copySkin(k)
            }
            if(n==6) stackCount[id]=0
        }
    }
    showPage(id,page)
    return PLUGIN_HANDLED
}
bool:placeBot(id,p,item){
    if(!is_user_alive(id)){ client_print(id,print_chat,"[BOOT] Spawn first."); return false; }
    new Float:a[3],Float:x[3]
    pev(id,pev_v_angle,a)
    if(item==6){
        if(bot[p]) client_print(id,print_chat,"[BOOT] Edge %.1f u | -1 = no edge",findEdge(p))
        else client_print(id,print_chat,"[BOOT] Place bot first.")
        return false
    }
    if(item==1){
        if(!(pev(id,pev_flags)&FL_ONGROUND) || (pev(id,pev_flags)&FL_DUCKING)){
            client_print(id,print_chat,"[BOOT] Stand on the floor.")
            return false
        }
        pev(id,pev_origin,saved[p])
        saved[p][2]+=1.0
        savedYaw[p]=a[1]
        placed[p]=true
        client_print(id,print_chat,"[BOOT] Saved. Choose jump type (2), step away, then spawn (3).")
        return false
    }
    if(item==3){
        if(!placed[p]){ client_print(id,print_chat,"[BOOT] Save first (1)."); return false; }
        xsCopy(saved[p],x)
        a[1]=savedYaw[p]
    }else if(item==5){
        if(!bot[p]){ client_print(id,print_chat,"[BOOT] Place bot first."); return false; }
        xsCopy(home[p],x)
    }else if(!aimFloor(id,x)){
        client_print(id,print_chat,"[BOOT] Aim at flat ground.")
        return false
    }
    if(item!=5 && partners[id]>1 && layout[id]!=LAYOUT_SINGLE) return placeGroup(id,x,a[1])
    if(stackCount[id]>1){
        client_print(id,print_chat,"[BOOT] Re-place the full group in row/line mode before moving one layer.")
        return false
    }
    if(!room(x,bot[p])){ client_print(id,print_chat,"[BOOT] Clear the start point."); return false; }
    if(!bot[p] && !createBot(p)) return false
    configureAt(p,x,a[1])
    client_print(id,print_chat,"[BOOT] %s placed. %s",letters[lane(p)],partners[id]>1?"Place all partners, then double E.":"Double E to start.")
    return true
}
xsCopy(const Float:src[3],Float:dst[3]){
    for(new k=0;k<3;k++) dst[k]=src[k]
}
// Validate the entire formation before creating or relocating any client.
bool:floorSlot(Float:x[3],skip){
    new Float:a[3],Float:z[3],Float:n[3],Float:f
    xsCopy(x,a)
    xsCopy(x,z)
    a[2]-=22.0
    z[2]-=52.0
    engfunc(EngFunc_TraceLine,a,z,IGNORE_MONSTERS,0,0)
    get_tr2(0,TR_flFraction,f)
    get_tr2(0,TR_vecPlaneNormal,n)
    if(f>=1.0 || n[2]<0.94 || get_tr2(0,TR_StartSolid)) return false
    get_tr2(0,TR_vecEndPos,x)
    x[2]+=37.0
    return room(x,skip)
}
configureAt(p,const Float:x[3],Float:yaw){
    xsCopy(x,home[p])
    heading[p]=yaw
    dir[p][0]=floatcos(yaw,degrees)
    dir[p][1]=floatsin(yaw,degrees)
    phase[p]=SETUP
    deadline[p]=get_gametime()+0.15
    taps[PERSON(p)]=0
    takeoff[p]=0.0
    edge[p]=wall[p]?0.0:findEdge(p)
}
bool:placeGroup(id,const Float:anchor[3],Float:yaw){
    new total=partners[id],needed,usedSlots,created[3],Float:spots[3][3]
    if(total<1 || total>3) return false
    for(new p=1;p<PAIRS;p++) if(bot[p]) usedSlots++
    for(new i=0;i<total;i++){
        new k=id+32*i
        if(!bot[k]){
            needed++
            if(nextCreate[k]>get_gametime()){
                client_print(id,print_chat,"[BOOT] Wait 2 seconds before creating again.")
                return false
            }
        }
    }
    if(usedSlots+needed>get_pcvar_num(limit) || get_playersnum(1)+needed>maxp){
        client_print(id,print_chat,"[BOOT] Need %d slots. Check boot_limit (%d) and maxplayers.",needed,get_pcvar_num(limit))
        return false
    }
    new bool:vertical=layout[id]==LAYOUT_STACK && total>1
    new Float:c=floatcos(yaw,degrees),Float:s=floatsin(yaw,degrees)
    // Anchor stays A. Try right/left, mirrored and single-file layouts.
    new bool:found
    if(vertical) found=stackPositions(id,anchor,spots,total)
    for(new pass=0;!vertical && pass<5;pass++){
        new plan=layout[id]==LAYOUT_LINE?4:(pass==4?4:pass)
        if(pass && layout[id]==LAYOUT_LINE) break
        found=true
        for(new i=0;i<total;i++){
            xsCopy(anchor,spots[i])
            new Float:offset=float(spacing[id]*i)
            if(plan==4){
                spots[i][0]-=c*offset
                spots[i][1]-=s*offset
            }else{
                if(i==2 && plan<2) offset=-float(spacing[id])
                if(plan==1 || plan==3) offset=-offset
                spots[i][0]+=s*offset
                spots[i][1]-=c*offset
            }
            if(!floorSlot(spots[i],bot[id+32*i])){
                found=false
                break
            }
            if(i){
                new Float:startPos[3],Float:f
                xsCopy(spots[0],startPos)
                engfunc(EngFunc_TraceLine,startPos,spots[i],IGNORE_MONSTERS,0,0)
                get_tr2(0,TR_flFraction,f)
                if(f<1.0){ found=false; break; }
            }
        }
        if(found) break
    }
    if(!found){
        client_print(id,print_chat,vertical?"[BOOT] Stack needs clear vertical space for %d layers.":"[BOOT] No room for %d. Clear start or change layout.",total)
        return false
    }
    for(new i=0;i<total;i++){
        new k=id+32*i
        if(bot[k]) continue
        if(!createBot(k)){
            for(new j=0;j<i;j++) if(created[j]) removeBot(id+j*32)
            client_print(id,print_chat,"[BOOT] Group cancelled. Existing partners kept.")
            return false
        }
        created[i]=1
    }
    stackCount[id]=vertical?total:0
    for(new i=0;i<total;i++) configureAt(id+i*32,spots[i],yaw)
    if(vertical) stackReset(id,get_gametime()+0.15)
    client_print(id,print_chat,vertical?"[BOOT] Stack x%d placed. Wait for Ready.":"[BOOT] Group x%d placed. Wait for Ready, then double E.",total)
    return true
}
public groupCmd(id){
    if(!allowed(id) || !is_user_alive(id)) return PLUGIN_HANDLED
    if(busy(id)){
        client_print(id,print_chat,"[BOOT] Wait for reset or use boot_reset.")
        return PLUGIN_HANDLED
    }
    new Float:x[3],Float:a[3]
    pev(id,pev_v_angle,a)
    if(aimFloor(id,x)) placeGroup(id,x,a[1])
    else client_print(id,print_chat,"[BOOT] Aim at flat ground.")
    return PLUGIN_HANDLED
}

// Measure free travel of a crouched GoldSrc player hull above a sloped floor.
Float:slopeGap(ent,Float:range,Float:normal[3]){
    new Float:a[3],Float:b[3],Float:f
    pev(ent,pev_origin,a)
    xsCopy(a,b)
    b[2]-=range
    engfunc(EngFunc_TraceHull,a,b,IGNORE_MONSTERS,HULL_HEAD,ent,0)
    get_tr2(0,TR_flFraction,f)
    get_tr2(0,TR_vecPlaneNormal,normal)
    if(f>=1.0 || get_tr2(0,TR_StartSolid)) return -1.0
    return f*range
}
monitorDuck(id,uc){
    new bool:held=(get_uc(uc,UC_Buttons)&IN_DUCK)!=0
    if(wasDucking[id] && !held && !(pev(id,pev_flags)&FL_ONGROUND) && (pev(id,pev_flags)&FL_DUCKING)){
        new Float:v[3],Float:n[3]
        pev(id,pev_velocity,v)
        if(v[2]<-50.0){
            new Float:d=slopeGap(id,128.0,n)
            if(d<0.0) client_print(id,print_chat,"[DB] Release: no surface within 128 u.")
            else client_print(id,print_chat,"[DB] %s | release %.2f u | drop %.0f u/s | XY %.0f u/s",n[2]>0.0 && n[2]<0.9999?"Slope":"Flat",d,-v[2],floatsqroot(v[0]*v[0]+v[1]*v[1]))
        }
    }
    wasDucking[id]=held
}
bool:duckInAir(p,b,dt){
    if(dbReleased[p]) return false
    new Float:v[3],Float:n[3]
    pev(b,pev_velocity,v)
    if(v[2]<-50.0 && (pev(b,pev_flags)&FL_DUCKING)){
        new Float:d=slopeGap(b,64.0,n)
        if(d>=0.0 && n[2]>0.0 && n[2]<0.9999 && d<=dbHeight[p]*0.1+float(dt)*0.0005*(-v[2])){
            dbReleased[p]=true
            client_print(PERSON(p),print_chat,"[DB %s] Released %.2f u above slope. Drop %.0f u/s.",letters[lane(p)],d,-v[2])
            return false
        }
    }
    return true
}
// Assisted variant: only the owner riding this bot, after a real jump.
// Restrict to a horizontal static slab with a clear standing hull above it.
bool:onHead(id,b){
    if(!is_user_alive(id) || !is_user_alive(b)) return false
    new Float:feet[3],Float:head[3],Float:a[3],Float:c[3]
    pev(id,pev_absmin,feet)
    pev(b,pev_absmax,head)
    pev(id,pev_origin,a)
    pev(b,pev_origin,c)
    return floatabs(feet[2]-head[2])<=6.0 && floatabs(a[0]-c[0])<28.0 && floatabs(a[1]-c[1])<28.0
}
bool:boardTop(id,Float:spot[3]){
    new Float:o[3],Float:end[3],Float:bottom[3],Float:n[3],Float:f
    pev(id,pev_origin,o)
    xsCopy(o,end)
    new Float:height=(pev(id,pev_flags)&FL_DUCKING)?18.0:36.0
    end[2]+=height+46.0
    engfunc(EngFunc_TraceLine,o,end,IGNORE_MONSTERS,id,0)
    get_tr2(0,TR_flFraction,f)
    get_tr2(0,TR_vecPlaneNormal,n)
    if(f>=1.0 || n[2]>-0.99 || get_tr2(0,TR_StartSolid)) return false
    new slab=get_tr2(0,TR_pHit)
    if(slab>0){
        new classname[32],Float:velocity[3]
        pev(slab,pev_classname,classname,charsmax(classname))
        pev(slab,pev_velocity,velocity)
        if(!equal(classname,"func_wall") || vector_length(velocity)>0.01) return false
    }
    get_tr2(0,TR_vecEndPos,bottom)
    xsCopy(bottom,end)
    end[2]+=33.0
    engfunc(EngFunc_TraceLine,end,o,IGNORE_MONSTERS,id,0)
    get_tr2(0,TR_flFraction,f)
    get_tr2(0,TR_vecPlaneNormal,n)
    if(f>=1.0 || n[2]<0.99 || get_tr2(0,TR_StartSolid) || get_tr2(0,TR_pHit)!=slab) return false
    get_tr2(0,TR_vecEndPos,spot)
    if(spot[2]<=bottom[2] || spot[2]-bottom[2]>32.1) return false
    spot[2]+=37.0
    return room(spot,id)
}
assistBoard(p,b){
    new id=PERSON(p),Float:spot[3],Float:zero[3]
    if(!rider[p] || !onHead(id,b) || !boardTop(id,spot)){
        client_print(id,print_chat,"[BOOT] Head boost: stand on bot under a clear thin platform.")
        return
    }
    if(pev(id,pev_flags)&FL_DUCKING) spot[2]-=18.0
    set_pev(id,pev_velocity,zero)
    set_pev(id,pev_basevelocity,zero)
    set_pev(id,pev_flags,pev(id,pev_flags)&~FL_ONGROUND)
    set_pev(id,pev_groundentity,0)
    engfunc(EngFunc_SetOrigin,id,spot)
    client_print(id,print_chat,"[BOOT] Assisted board boost.")
}

bool:aimFloor(p,Float:x[3]){
    new Float:o[3],Float:v[3],Float:end[3],Float:n[3]
    pev(p,pev_origin,o)
    pev(p,pev_view_ofs,v)
    for(new k=0;k<3;k++) o[k]+=v[k]
    pev(p,pev_v_angle,v)
    engfunc(EngFunc_MakeVectors,v)
    global_get(glb_v_forward,v)
    for(new k=0;k<3;k++) end[k]=o[k]+v[k]*4096.0
    engfunc(EngFunc_TraceLine,o,end,IGNORE_MONSTERS,p,0)
    new Float:f
    get_tr2(0,TR_flFraction,f)
    get_tr2(0,TR_vecPlaneNormal,n)
    get_tr2(0,TR_vecEndPos,x)
    x[2]+=37.0
    return f<1.0 && n[2]>0.94
}
bool:room(const Float:x[3],skip){
    engfunc(EngFunc_TraceHull,x,x,DONT_IGNORE_MONSTERS,HULL_HUMAN,skip,0)
    return !get_tr2(0,TR_StartSolid) && !get_tr2(0,TR_AllSolid)
}
// Probe below the runway centerline. A step of up to 18 units is walkable.
bool:support(p,Float:d){
    new Float:a[3],Float:b[3],Float:f
    for(new k=0;k<2;k++) a[k]=b[k]=home[p][k]+dir[p][k]*d
    a[2]=home[p][2]-17.0
    b[2]=home[p][2]-37.0-DROP-0.5
    engfunc(EngFunc_TraceLine,a,b,IGNORE_MONSTERS,0,0)
    get_tr2(0,TR_flFraction,f)
    return f<1.0 || get_tr2(0,TR_StartSolid)!=0
}
Float:findEdge(p){
    if(!support(p,0.0)) return -1.0
    for(new i=4;i<=SEARCH_LIMIT;i+=4){
        if(support(p,float(i))) continue
        new Float:lo=float(i-4),Float:hi=float(i)
        for(new j=0;j<6;j++){
            new Float:mid=(lo+hi)*0.5
            if(support(p,mid)) lo=mid
            else hi=mid
        }
        return hi
    }
    return -1.0
}
bool:createBot(p){
    new count
    for(new i=1;i<PAIRS;i++) if(bot[i]) count++
    if(count>=get_pcvar_num(limit) || get_gametime()<nextCreate[p]){
        client_print(PERSON(p),print_chat,"[BOOT] Bot limit or cooldown (2 s).")
        return false
    }
    nextCreate[p]=get_gametime()+2.0
    new name[32],reject[128]
    formatex(name,charsmax(name),"Boot_%d_%s",get_user_userid(PERSON(p)),letters[lane(p)])
    new b=engfunc(EngFunc_CreateFakeClient,name)
    if(!b){ client_print(PERSON(p),print_chat,"[BOOT] No free player slot."); return false; }
    engfunc(EngFunc_FreeEntPrivateData,b)
    if(!dllfunc(MetaFunc_CallGameEntity,"player",b)){
        server_cmd("kick #%d",get_user_userid(b))
        client_print(PERSON(p),print_chat,"[BOOT] Player initialization failed.")
        return false
    }
    set_pev(b,pev_flags,pev(b,pev_flags)|FL_FAKECLIENT)
    new info=engfunc(EngFunc_GetInfoKeyBuffer,b)
    engfunc(EngFunc_SetClientKeyValue,b,info,"model","urban")
    engfunc(EngFunc_SetClientKeyValue,b,info,"_vgui_menus","0")
    if(!dllfunc(DLLFunc_ClientConnect,b,name,"127.0.0.1",reject,charsmax(reject))){
        server_cmd("kick #%d",get_user_userid(b))
        client_print(PERSON(p),print_chat,"[BOOT] Connect denied: %s",reject)
        return false
    }
    dllfunc(DLLFunc_ClientPutInServer,b)
    set_pev(b,pev_flags,pev(b,pev_flags)|FL_FAKECLIENT)
    bot[p]=b
    owner[b]=p
    return true
}
bool:prepareBot(p){
    new b=bot[p]
    if(!b || !is_user_connected(b)) return false
    new CsTeams:t=cs_get_user_team(PERSON(p))
    if(t!=CS_TEAM_T && t!=CS_TEAM_CT){ removeBot(p); return false; }
    if(cs_get_user_team(b)!=t || !is_user_alive(b)){
        cs_set_user_team(b,t,t==CS_TEAM_T?CS_T_LEET:CS_CT_URBAN)
        ExecuteHamB(Ham_CS_RoundRespawn,b)
        if(!is_user_alive(b)){
            client_print(PERSON(p),print_chat,"[BOOT] Spawn failed. Check CS team / HNS rules.")
            removeBot(p)
            return false
        }
    }
    return true
}
returnHome(p){
    phase[p]=BLOCKED
    retry[p]=get_gametime()+0.5
    if(!prepareBot(p) || !room(home[p],bot[p])) return
    placeAtHome(p)
}
placeAtHome(p){
    new b=bot[p],Float:zero[3],Float:a[3]
    set_pev(b,pev_velocity,zero)
    set_pev(b,pev_basevelocity,zero)
    set_pev(b,pev_takedamage,0.0)
    set_pev(b,pev_movetype,MOVETYPE_WALK)
    set_pev(b,pev_solid,SOLID_SLIDEBOX)
    a[1]=heading[p]
    set_pev(b,pev_flags,(pev(b,pev_flags)|FL_FAKECLIENT)&~FL_ONGROUND)
    set_pev(b,pev_groundentity,0)
    set_pev(b,pev_angles,a)
    set_pev(b,pev_v_angle,a)
    set_pev(b,pev_fixangle,1)
    set_pev(b,pev_button,0)
    set_pev(b,pev_oldbuttons,0)
    new Float:dst[3]
    xsCopy(home[p],dst)
    if(pev(b,pev_flags)&FL_DUCKING) dst[2]-=18.0
    engfunc(EngFunc_SetOrigin,b,dst)
    copySkin(p)
    phase[p]=READY
    lastMove[p]=get_gametime()
    taps[p]=0
}
public refreshModels(){
    for(new k=1;k<PAIRS;k++){
        if(bot[k] && phase[k]==READY && mirror[PERSON(k)] && is_user_alive(PERSON(k))) copySkin(k)
    }
}
copySkin(p){
    new id=PERSON(p),b=bot[p]
    if(!b || !is_user_connected(b) || !is_user_connected(id)) return
    if(!mirror[id]){
        cs_reset_user_model(b)
        set_pev(b,pev_skin,0)
        return
    }
    if(!is_user_alive(id)) return
    new model[64],cur[64]
    cs_get_user_model(id,model,charsmax(model))
    cs_get_user_model(b,cur,charsmax(cur))
    if(model[0] && !equal(model,"player") && !equal(model,cur)) cs_set_user_model(b,model)
    set_pev(b,pev_skin,pev(id,pev_skin))
}
public resetCmd(id){
    if(allowed(id)){
        taps[id]=0
        if(stackCount[id]>1) stackReset(id,get_gametime())
        else for(new k=id;k<=id+64;k+=32) if(bot[k]) returnHome(k)
    }
    return PLUGIN_HANDLED
}
public delCmd(id){
    if(allowed(id)){ removeBot(id); removeBot(id+32); removeBot(id+64); stackCount[id]=0; }
    return PLUGIN_HANDLED
}
public inputCmd(id,uc,seed){
    if(monitor[id] && is_user_alive(id)) monitorDuck(id,uc)
    if(!bot[id] || !is_user_alive(id)) return FMRES_IGNORED
    new buttons=get_uc(uc,UC_Buttons)
    new bool:jump=(buttons&IN_JUMP)!=0
    new Float:now=get_gametime()
    if(jump && !jumpHeld[id] && stackCount[id]>1 && stackPhase[id]==STACK_ARMED && now>=stackDue[id] && now<=stackEnd[id]){
        new top=bot[id+(stackCount[id]-1)*32]
        if((pev(id,pev_flags)&FL_ONGROUND) && stackStable(id) && (!needsTop[id] || onHead(id,top)))
            scheduleStack(id,now,false)
    }
    jumpHeld[id]=jump
    new bool:down=(buttons&IN_USE)!=0
    if(down && !pressed[id] && phase[id]==READY){
        if(taps[id] && now-lastTap[id]<=window10[id]*0.1){
            taps[id]=0
            start(id)
        }else{
            lastTap[id]=now
            taps[id]=1
        }
    }
    pressed[id]=down
    return FMRES_IGNORED
}
Float:remaining(p,const Float:x[3]){
    return edge[p]-(x[0]-home[p][0])*dir[p][0]-(x[1]-home[p][1])*dir[p][1]
}
bool:atStart(p){
    new b=bot[p],Float:x[3]
    if(!b || !is_user_alive(b) || !(pev(b,pev_flags)&FL_ONGROUND)) return false
    pev(b,pev_origin,x)
    return get_distance_f(x,home[p])<5.0
}
public start(id){
    if(!allowed(id) || !is_user_alive(id)) return PLUGIN_HANDLED
    taps[id]=0
    if(partners[id]>1 && layout[id]==LAYOUT_STACK) return startStack(id)
    if(stackCount[id]>1){
        client_print(id,print_chat,"[BOOT] Re-place group to apply new layout.")
        return PLUGIN_HANDLED
    }
    new last=id+(partners[id]-1)*32
    // Check every partner before arming any of them.
    for(new k=id;k<=last;k+=32){
        if(phase[k]!=READY || !atStart(k)){
            client_print(id,print_chat,"[BOOT] %s not ready. Check spawn or reset.",letters[lane(k)])
            return PLUGIN_HANDLED
        }
        if(!wall[k]){
            edge[k]=findEdge(k)
            if(edge[k]<=float(distance10[k])*0.1+1.0){
                client_print(id,print_chat,"[BOOT] %s: no edge or short runway (%.1f u).",letters[lane(k)],edge[k])
                return PLUGIN_HANDLED
            }
        }
    }
    new Float:now=get_gametime()
    for(new k=id;k<=last;k+=32){
        copySkin(k)
        target[k]=float(distance10[k])*0.1
        takeoff[k]=jumpSpeed[k]=duration[k]=0.0
        dbReleased[k]=rider[k]=false
        phase[k]=COUNTDOWN
        prep[k]=float(delay10[id]+gap10[k])*0.1
        deadline[k]=now+prep[k]
    }
    return PLUGIN_HANDLED
}
waitReset(p,Float:now){
    phase[p]=RETURNING
    new id=PERSON(p)
    deadline[p]=now+float(jumpKind[p]==WALLJUMP?wallReset10[id]:reset10[id])*0.1
}
public frame(){
    new Float:now=get_gametime()
    for(new id=1;id<=maxp;id++) if(stackCount[id]>1) tickStack(id,now)
    for(new p=1;p<PAIRS;p++){
        new b=bot[p]
        if(!b || !is_user_connected(b)) continue
        if(isStackSlot(p)){
            new id=PERSON(p)
            if(stackPhase[id]==STACK_PLACE) continue
            new msStack=clamp(floatround((now-lastMove[p])*1000.0,floatround_floor),0,100)
            if(msStack<1) continue
            lastMove[p]+=float(msStack)*0.001
            if(now-lastMove[p]>0.1) lastMove[p]=now
            while(msStack>0){
                new tick=min(msStack,8)
                msStack-=tick
                if(!moveStackBot(p,b,tick,now)) break
            }
            continue
        }
        if(phase[p]==SETUP || phase[p]==RETURNING){
            if(now>=deadline[p]) returnHome(p)
            continue
        }
        if(phase[p]==BLOCKED){
            if(now>=retry[p]) returnHome(p)
            continue
        }
        if(!is_user_alive(b)){ waitReset(p,now); continue; }
        if(phase[p]==COUNTDOWN && now>=deadline[p]){
            if(!atStart(p)){
                client_print(PERSON(p),print_chat,"[BOOT] Start moved. Resetting.")
                returnHome(p)
                continue
            }
            phase[p]=RUNNING
            deadline[p]=now+float(SEARCH_LIMIT)/float(speed[p])+2.0
        }
        new ms=floatround((now-lastMove[p])*1000.0,floatround_floor)
        if(ms<1) continue
        if(ms>100){ ms=100; lastMove[p]=now; }
        else lastMove[p]+=float(ms)*0.001
        // Short movement commands reduce error near the chosen takeoff distance.
        while(ms>0){
            new dt=min(ms,8)
            if(phase[p]==RUNNING && !wall[p]){
                new Float:pos[3]
                pev(b,pev_origin,pos)
                if(remaining(p,pos)<target[p]+4.0) dt=1
            }
            if(jumpKind[p]==DUCKBUG && phase[p]==FLYING && !dbReleased[p]){
                new Float:vNow[3]
                pev(b,pev_velocity,vNow)
                if(vNow[2]<-50.0) dt=1
            }
            ms-=dt
            if(!moveBot(p,b,dt,now)) break
        }
    }
}
bool:isStackSlot(p){
    new id=PERSON(p)
    return stackCount[id]>1 && lane(p)<stackCount[id]
}
bool:stackSpace(id,const Float:x[3]){
    engfunc(EngFunc_TraceHull,x,x,IGNORE_MONSTERS,HULL_HUMAN,0,0)
    if(get_tr2(0,TR_StartSolid) || get_tr2(0,TR_AllSolid)) return false
    for(new ent=1;ent<=maxp;ent++){
        if(!is_user_alive(ent)) continue
        // Group members are moved together after validating all target hulls.
        if(owner[ent] && PERSON(owner[ent])==id) continue
        new Float:lo[3],Float:hi[3]
        pev(ent,pev_absmin,lo)
        pev(ent,pev_absmax,hi)
        if(x[0]+16.0>lo[0] && x[0]-16.0<hi[0] &&
            x[1]+16.0>lo[1] && x[1]-16.0<hi[1] &&
            x[2]+36.0>lo[2] && x[2]-36.0<hi[2]) return false
    }
    return true
}
bool:stackPositions(id,const Float:anchor[3],Float:spots[3][3],count){
    new Float:a[3],Float:b[3],Float:n[3],Float:f
    xsCopy(anchor,a)
    xsCopy(anchor,b)
    a[2]-=22.0
    b[2]-=52.0
    engfunc(EngFunc_TraceLine,a,b,IGNORE_MONSTERS,0,0)
    get_tr2(0,TR_flFraction,f)
    get_tr2(0,TR_vecPlaneNormal,n)
    if(f>=1.0 || n[2]<0.94 || get_tr2(0,TR_StartSolid)) return false
    get_tr2(0,TR_vecEndPos,a)
    a[2]+=37.0
    for(new i=0;i<count;i++){
        xsCopy(a,spots[i])
        spots[i][2]+=72.5*float(i)
        if(!stackSpace(id,spots[i])) return false
    }
    return true
}
stackMark(id,value){
    for(new i=0;i<stackCount[id];i++){
        new k=id+i*32
        if(bot[k]) phase[k]=value
    }
}
stackReset(id,Float:when){
    if(stackCount[id]<2) return
    stackPhase[id]=STACK_PLACE
    stackDue[id]=when
    taps[id]=0
    stackMark(id,SETUP)
}
bool:stackComplete(id){
    for(new i=0;i<stackCount[id];i++){
        new b=bot[id+i*32]
        if(!b || !is_user_connected(b)) return false
    }
    return true
}
bool:stackStable(id){
    if(!stackComplete(id)) return false
    for(new i=0;i<stackCount[id];i++){
        new k=id+i*32,b=bot[k]
        if(!atStart(k) || (pev(b,pev_flags)&FL_DUCKING)) return false
        if(i && (!onHead(b,bot[k-32]) || pev(b,pev_groundentity)!=bot[k-32])) return false
    }
    return true
}
bool:restoreStack(id){
    new count=stackCount[id]
    if(!stackComplete(id)) return false
    for(new i=0;i<count;i++){
        new k=id+i*32
        if(!stackSpace(id,home[k])) return false
    }
    for(new i=0;i<count;i++){
        new k=id+i*32
        if(!prepareBot(k)) return false
    }
    for(new i=0;i<count;i++){
        new k=id+i*32
        placeAtHome(k)
        phase[k]=SETUP
    }
    return true
}
stackNotice(id,const message[],Float:now){
    if(now>=stackWarn[id]){
        client_print(id,print_chat,message)
        stackWarn[id]=now+3.0
    }
}
public tickStack(id,Float:now){
    if(stackCount[id]<2) return
    if(!stackComplete(id)){
        stackMark(id,BLOCKED)
        stackPhase[id]=STACK_PLACE
        stackDue[id]=now+0.5
        return
    }
    switch(stackPhase[id]){
        case STACK_PLACE:{
            if(now<stackDue[id]) return
            if(restoreStack(id)){
                stackPhase[id]=STACK_SETTLE
                stackDue[id]=now+0.3
            }else{
                stackMark(id,BLOCKED)
                stackDue[id]=now+0.5
                stackNotice(id,"[BOOT] Stack blocked. Clear column / check player collision.",now)
            }
        }
        case STACK_SETTLE:{
            if(now<stackDue[id]) return
            if(stackStable(id)){
                stackMark(id,READY)
                stackPhase[id]=STACK_IDLE
            }else{
                stackMark(id,BLOCKED)
                stackPhase[id]=STACK_PLACE
                stackDue[id]=now+0.5
                stackNotice(id,"[BOOT] Stack did not settle. Check semiclip and solid teammate collision.",now)
            }
        }
        case STACK_IDLE:{
            if(!stackStable(id)){
                stackMark(id,BLOCKED)
                stackPhase[id]=STACK_PLACE
                stackDue[id]=now+0.5
            }
        }
        case STACK_ARMED:{
            if(!stackStable(id)){
                stackReset(id,now+0.1)
                stackNotice(id,"[BOOT] Stack moved while armed. Re-arming required.",now)
            }else if(now>stackEnd[id]){
                stackMark(id,READY)
                stackPhase[id]=STACK_IDLE
                client_print(id,print_chat,"[BOOT] Jump trigger expired. Double E to arm again.")
            }
        }
        case STACK_ACTIVE:{
            if(now<stackEnd[id]){
                for(new i=0;i<stackCount[id];i++){
                    new k=id+i*32,b=bot[k]
                    if(phase[k]!=RETURNING) return
                    if(is_user_alive(b) && !(pev(b,pev_flags)&FL_ONGROUND)) return
                }
            }
            stackMark(id,RETURNING)
            stackPhase[id]=STACK_COOLDOWN
            stackDue[id]=now+float(wallReset10[id])*0.1
            for(new i=0;i<stackCount[id];i++) deadline[id+i*32]=stackDue[id]
        }
        case STACK_COOLDOWN:{
            if(now>=stackDue[id]){
                if(stackStable(id)){
                    stackMark(id,READY)
                    stackPhase[id]=STACK_IDLE
                }else stackReset(id,now)
            }
        }
    }
}
startStack(id){
    if(stackCount[id]!=partners[id] || stackPhase[id]!=STACK_IDLE || !stackStable(id)){
        client_print(id,print_chat,"[BOOT] Place the entire stack and wait for all layers Ready.")
        return PLUGIN_HANDLED
    }
    new top=bot[id+(stackCount[id]-1)*32]
    if(needsTop[id] && !onHead(id,top)){
        client_print(id,print_chat,"[BOOT] Stand on the top partner, then double E.")
        return PLUGIN_HANDLED
    }
    new Float:now=get_gametime()
    if(followPlayerJump[id]){
        for(new k=id;k<id+stackCount[id]*32;k+=32) stackDone[k]=0
        stackMark(id,COUNTDOWN)
        stackPhase[id]=STACK_ARMED
        stackDue[id]=now+float(delay10[id])*0.1
        stackEnd[id]=stackDue[id]+8.0
        client_print(id,print_chat,"[BOOT] Armed. Jump after the countdown; relay follows your input.")
    }else scheduleStack(id,now,true)
    return PLUGIN_HANDLED
}
scheduleStack(id,Float:now,bool:applyDelay){
    new base=applyDelay?delay10[id]:0,previous=-100
    for(new order=0;order<stackCount[id];order++){
        new i=stackOrder[id]==0?order:stackCount[id]-1-order,k=id+i*32
        new scheduled=max(base+gap10[k]+stackGap10[id]*order,previous+stackGap10[id])
        previous=scheduled
        prep[k]=float(scheduled)*0.1
        copySkin(k)
        duration[k]=jumpSpeed[k]=takeoff[k]=0.0
        stackDone[k]=0
        firstTakeoff[k]=0.0
        contactSince[k]=-1.0
        phase[k]=COUNTDOWN
        deadline[k]=now+prep[k]
        lastMove[k]=now
    }
    stackEnd[id]=now+60.0
    stackPhase[id]=STACK_ACTIVE
}
// The next jump can only be sent after a confirmed landing. For an upper
// layer the support must be its actual lower teammate, not the map floor.
bool:relayContact(p,b){
    if(!(pev(b,pev_flags)&FL_ONGROUND)) return false
    if(!lane(p)) return true
    new lower=bot[p-32]
    return lower && is_user_alive(lower) && pev(b,pev_groundentity)==lower && onHead(b,lower)
}
bool:repeatContact(p,b){
    if(!relayContact(p,b)) return false
    // Wait for the lower tier's first successful takeoff. Never repeat merely
    // because the upper tier fell back before its partner began the relay.
    return !lane(p) || stackDone[p-32]>0
}
relayPredecessor(p){
    new id=PERSON(p),i=lane(p)
    if(stackOrder[id]==0) return i?p-32:0
    return i<stackCount[id]-1?p+32:0
}
bool:moveStackBot(p,b,dt,Float:now){
    new id=PERSON(p),Float:a[3],buttons
    a[1]=heading[p]
    if(!is_user_alive(b)){
        phase[p]=RETURNING
        if(stackPhase[id]!=STACK_ACTIVE) stackReset(id,now+0.1)
        return false
    }
    // Do not reset a layer independently while another layer is still jumping.
    if(stackPhase[id]==STACK_ACTIVE && phase[p]==COUNTDOWN){
        new prev=relayPredecessor(p)
        if(prev && !stackDone[prev]){
            if(phase[prev]==RETURNING){
                phase[p]=RETURNING
                client_print(id,print_chat,"[BOOT] %s: previous layer missed its jump.",letters[lane(p)])
            }
        }else{
            // Enforce the gap after the predecessor ACTUALLY takes off,
            // not only after the planned command time.
            if(prev) deadline[p]=floatmax(deadline[p],firstTakeoff[prev]+float(stackGap10[id])*0.1)
            if(now>=deadline[p]){
                if(!relayContact(p,b)){
                    // A lower tier can move the start away. Give a small window for real contact.
                    if(now-deadline[p]>0.15){
                        client_print(id,print_chat,"[BOOT] %s missed head contact. Adjust relay timing.",letters[lane(p)])
                        phase[p]=RETURNING
                    }
                }else{
                    buttons=IN_JUMP
                    phase[p]=LIFT
                    deadline[p]=now+0.35
                }
            }
        }
    }else if(stackPhase[id]==STACK_ACTIVE && phase[p]==RECONTACT){
        if(now>=deadline[p]){
            phase[p]=RETURNING
            client_print(id,print_chat,"[BOOT] %s: jump %d/%d, no valid head contact. Adjust relay timing.",letters[lane(p)],stackDone[p]+1,jumpLimit[p])
        }else if(repeatContact(p,b)){
            if(contactSince[p]<0.0) contactSince[p]=now
            if(now-contactSince[p]+0.0001>=float(again10[p])*0.1){
                // One distinct input pulse, already released during the
                // first flight. No air jump or synthetic velocity.
                buttons=IN_JUMP
                phase[p]=LIFT
                deadline[p]=now+0.35
            }
        }else contactSince[p]=-1.0
    }
    engfunc(EngFunc_RunPlayerMove,b,a,0.0,0.0,0.0,buttons,0,dt)
    if(bot[p]!=b || !is_user_alive(b)) return false
    new flags=pev(b,pev_flags)
    if(stackPhase[id]==STACK_ACTIVE){
        new Float:v[3]
        if(phase[p]==LIFT) pev(b,pev_velocity,v)
        if(phase[p]==LIFT && !(flags&FL_ONGROUND) && v[2]>0.0){
            phase[p]=FLYING
            attempts[p]++
            if(!stackDone[p]) firstTakeoff[p]=now
            stackDone[p]++
            airStart[p]=now
            deadline[p]=now+15.0
        }else if(phase[p]==FLYING && (flags&FL_ONGROUND)){
            duration[p]+=now-airStart[p]
            if(stackDone[p]<jumpLimit[p]){
                phase[p]=RECONTACT
                contactSince[p]=repeatContact(p,b)?now:-1.0
                deadline[p]=now+float(catch10[p])*0.1
            }else phase[p]=RETURNING
        }else if((phase[p]==LIFT || phase[p]==FLYING) && now>=deadline[p]){
            phase[p]=RETURNING
            client_print(id,print_chat,"[BOOT] %s: jump blocked / timed out (%d/%d).",letters[lane(p)],stackDone[p],jumpLimit[p])
        }
    }
    return true
}

bool:moveBot(p,b,dt,Float:now){
    new Float:a[3],Float:walk,buttons
    a[1]=heading[p]
    if(phase[p]==RUNNING && wall[p]){
        if(jumpKind[p]==HEADBOOST) rider[p]=onHead(PERSON(p),b)
        // One pulse only, followed by release even if the engine denies the jump.
        buttons=IN_JUMP
        phase[p]=LIFT
        deadline[p]=now+0.35
    }else if(phase[p]==RUNNING){
        new Float:x[3],Float:v[3]
        pev(b,pev_origin,x)
        pev(b,pev_velocity,v)
        new Float:dx=x[0]-home[p][0],Float:dy=x[1]-home[p][1]
        new Float:left=edge[p]-dx*dir[p][0]-dy*dir[p][1]
        new Float:rate=floatmax(0.0,v[0]*dir[p][0]+v[1]*dir[p][1])
        if(now>deadline[p] || floatabs(dx*dir[p][1]-dy*dir[p][0])>12.0 || left<target[p]-1.0 || !(pev(b,pev_flags)&FL_ONGROUND)){
            client_print(PERSON(p),print_chat,"[BOOT] Run interrupted. Check path, freeze time or collision.")
            waitReset(p,now)
            return false
        }
        walk=float(speed[p])
        buttons=IN_FORWARD
        if(left<=target[p]+rate*float(dt)*0.0005){
            jumpSpeed[p]=rate
            buttons|=IN_JUMP
            takeoff[p]=left
            phase[p]=LIFT
            deadline[p]=now+0.35
        }
    }else if(!wall[p] && (phase[p]==LIFT || phase[p]==FLYING)){
        walk=float(speed[p])
        buttons=IN_FORWARD
    }
    if(jumpKind[p]==DUCKBUG && phase[p]==FLYING && duckInAir(p,b,dt)) buttons|=IN_DUCK
    set_pev(b,pev_maxspeed,float(speed[p]))
    engfunc(EngFunc_RunPlayerMove,b,a,walk,0.0,0.0,buttons,0,dt)
    if(bot[p]!=b) return false
    if(!is_user_alive(b)){ waitReset(p,now); return false; }
    new grounded=pev(b,pev_flags)&FL_ONGROUND
    if(phase[p]==LIFT && !grounded){
        if(jumpKind[p]==HEADBOOST) assistBoard(p,b)
        phase[p]=FLYING
        airStart[p]=now
        attempts[p]++
        deadline[p]=now+15.0
    }else if(phase[p]==FLYING && grounded){
        if(jumpKind[p]==DUCKBUG && !dbReleased[p])
            client_print(PERSON(p),print_chat,"[DB %s] No slope release. Try another ramp or height.",letters[lane(p)])
        duration[p]=now-airStart[p]
        new Float:zero[3]
        set_pev(b,pev_velocity,zero)
        waitReset(p,now)
        return false
    }else if((phase[p]==LIFT || phase[p]==FLYING) && now>=deadline[p]){
        client_print(PERSON(p),print_chat,"[BOOT] Jump / landing timeout.")
        waitReset(p,now)
        return false
    }
    return true
}
new const rgb[][]={{99,207,255},{90,242,182},{255,188,76},{203,166,255}}
new const Float:posX[]={0.715,0.04,-1.0,0.715}
new const Float:posY[]={0.155,0.155,0.09,0.62}
hudRow(p,Float:now,line[],n){
    new id=PERSON(p),mode[32],info[64],bar[13]
    if(!bot[p]){
        formatex(line,n,"%s   /   Place partner",letters[lane(p)])
        return
    }
    if(isStackSlot(p)) formatex(mode,charsmax(mode),"STACK %d/%d",stackDone[p],jumpLimit[p])
    else if(jumpKind[p]==DUCKBUG) copy(mode,charsmax(mode),"DB")
    else if(jumpKind[p]==HEADBOOST) copy(mode,charsmax(mode),"HEAD")
    else if(wall[p]) copy(mode,charsmax(mode),"WALL")
    else formatex(mode,charsmax(mode),"RUN %.1fu",distance10[p]*0.1)
    new Float:rem=floatmax(0.0,deadline[p]-now)
    switch(phase[p]){
        case COUNTDOWN:{
            if(isStackSlot(p) && stackPhase[id]==STACK_ARMED){
                if(now<stackDue[id]) formatex(info,charsmax(info),"Arm  %.1fs",stackDue[id]-now)
                else formatex(info,charsmax(info),"YOUR JUMP  %.1fs",floatmax(0.0,stackEnd[id]-now))
            }else if(isStackSlot(p) && stackPhase[id]==STACK_ACTIVE && relayPredecessor(p) && !stackDone[relayPredecessor(p)]){
                copy(info,charsmax(info),"Wait relay")
            }else{
                new fill=clamp(floatround(12.0*(1.0-rem/floatmax(0.01,prep[p]))),0,12)
                for(new i=0;i<12;i++) bar[i]=i<fill?'|':'.'
                formatex(info,charsmax(info),"[%s]  %.1fs",bar,rem)
            }
        }
        case RECONTACT:{
            if(contactSince[p]>=0.0) formatex(info,charsmax(info),"Next jump  %.1fs",floatmax(0.0,float(again10[p])*0.1-(now-contactSince[p])))
            else formatex(info,charsmax(info),"Catch head  %.1fs",rem)
        }
        case RETURNING:{
            if(isStackSlot(p) && stackPhase[id]==STACK_ACTIVE) copy(info,charsmax(info),"Wait for group")
            else formatex(info,charsmax(info),"Return  %.1fs",rem)
        }
        case RUNNING:{
            new Float:x[3]
            pev(bot[p],pev_origin,x)
            formatex(info,charsmax(info),"Edge  %.1f u",remaining(p,x))
        }
        case READY: copy(info,charsmax(info),"Ready")
        case BLOCKED: copy(info,charsmax(info),"Clear start")
        default: copy(info,charsmax(info),labels[phase[p]])
    }
    new len=formatex(line,n,"%s   %s   /   %s",letters[lane(p)],mode,info)
    if(detail[id]<2) return
    if(isStackSlot(p)) formatex(line[len],n-len,"^n#%02d    Air total %.2f s",attempts[p],duration[p])
    else if(wall[p]) formatex(line[len],n-len,"^n#%02d    Single jump    %.2f s",attempts[p],duration[p])
    else if(takeoff[p]>0.0) formatex(line[len],n-len,"^n#%02d    %.2f u    %.0f u/s",attempts[p],takeoff[p],jumpSpeed[p])
    else formatex(line[len],n-len,"^n#%02d    %.1f u    %d u/s",attempts[p],edge[p],speed[p])
}
public display(){
    new Float:now=get_gametime()
    for(new id=1;id<=maxp;id++){
        if(!detail[id] || !is_user_connected(id) || (!bot[id] && !bot[id+32] && !bot[id+64])) continue
        new text[512],part[160],c=theme[id],loc=corner[id],bool:ready=true
        for(new i=0;i<partners[id];i++){
            new k=id+i*32
            if(phase[k]!=READY) ready=false
            hudRow(k,now,part,charsmax(part))
            if(i) add(text,charsmax(text),"^n^n")
            add(text,charsmax(text),part)
        }
        new Float:y=posY[loc]
        if(loc==3 && partners[id]==3 && detail[id]==2) y=0.49
        set_hudmessage(rgb[c][0],rgb[c][1],rgb[c][2],posX[loc],y,0,0.0,0.20,0.0,0.0,-1)
        ShowSyncHudMsg(id,syncHud,"BOOT   /   %dP %s  %s^n--------------------------^n%s",partners[id]+1,stackCount[id]>1?"STACK":"",ready?"[ E + E ]":"",text)
    }
}
