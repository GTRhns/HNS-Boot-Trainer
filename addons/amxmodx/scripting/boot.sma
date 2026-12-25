#include <amxmodx>
#include <amxmisc>
#include <fakemeta>
#include <cstrike>
#include <hamsandwich>
#if defined BOOT_HNSM
native bool:hnsm_in_training()
#else
#include <hns_matchsystem>
#endif

#define MAX_BOTS 31
#define PAIRS (32*MAX_BOTS+1)
#define LAST_LANE (32*(MAX_BOTS-1))
PERSON(p){ return (p-1)%32+1; }
lane(p){ return (p-1)/32; }
new const letters[][]={"A","B","C","D","E","F","G","H","I","J","K","L","M","N","O","P","Q","R","S","T","U","V","W","X","Y","Z","AA","AB","AC","AD","AE"}

#define SEARCH_LIMIT 2048
#define DROP 18.0



enum { NONE, SETUP, READY, RUNNING, LIFT, FLYING, RETURNING, BLOCKED, COUNTDOWN, RECONTACT }
new const labels[][]={"Off","Spawn","Ready","Run","Jump","Air","Reset","Blocked","Get ready","Recontact"}
new bot[PAIRS], owner[PAIRS], phase[PAIRS], taps[PAIRS], speed[PAIRS], attempts[PAIRS]
new bool:pressed[PAIRS], bool:placed[PAIRS],bool:newlyCreated[PAIRS]
new Float:home[PAIRS][3], Float:heading[PAIRS], Float:dir[PAIRS][3]
new Float:edge[PAIRS], Float:target[PAIRS], Float:takeoff[PAIRS], Float:deadline[PAIRS]
new Float:lastTap[PAIRS], Float:lastMove[PAIRS], Float:retry[PAIRS], Float:nextCreate[PAIRS]
// Slots 1..32 are A, 33..64 are B, 65..96 are C. Only PERSON(slot) is a player index.
enum { NORMAL, WALLJUMP, DUCKBUG, HEADBOOST }
new const jumpName[][]={"正常跳","顶墙跳","DuckBug","顶头跳"}
enum { LAYOUT_STACK, LAYOUT_ROW, LAYOUT_LINE, LAYOUT_SINGLE, LAYOUT_HEADRUN, LAYOUT_CUSTOM }
new const layoutName[][]={"垂直接力","横排独立","前后独立","单独调整","头顶助跑","自定义叠层"}
enum { ROLE_AUTO, ROLE_RELAY, ROLE_HOLD, ROLE_RUN }
new const roleName[][]={"自动","接力跳","固定支撑","助跑跳"}
new bool:backEdited[PAIRS],bool:freeRun[PAIRS],bool:fixedRun[PAIRS]
new runLength10[PAIRS]
new layerRole[PAIRS],builtRole[PAIRS],back10[PAIRS],side10[PAIRS],yawOffset[PAIRS],headDist10[PAIRS],builtLayout[33]
new stableModelIndex[PAIRS],Float:modelRetry[PAIRS],stockT,stockCT
new Float:groupYaw[33]
new bool:geometryDirty[33]
new jumpKind[PAIRS],layout[33],spacing[33],dbHeight[PAIRS],jumpParent[33]
new bool:dbReleased[PAIRS],bool:rider[PAIRS],bool:monitor[33],bool:wasDucking[33]
new bool:wall[PAIRS],partners[33],focus[33],bool:coarse[33],bool:mirror[33]
new distance10[PAIRS],delay10[33],gap10[PAIRS],reset10[33],wallReset10[33],window10[33],theme[33],corner[33],detail[33]
new Float:prep[PAIRS],Float:jumpSpeed[PAIRS],Float:airStart[PAIRS],Float:duration[PAIRS]
new Float:saved[PAIRS][3], Float:savedYaw[PAIRS]
new limit, admins, syncHud, maxp, aimRange
new bool:g_bModeWasTraining
new bool:englishHud[33],stackFailLayer[33],settleFails[33],spawnFails[PAIRS],Float:checkSpawn[PAIRS]

// GoldSrc standing player hull = 32 x 32 x 72. Keep each layer separate by 0.5 u,
// then let normal player movement settle the actual head contact.
enum { STACK_IDLE, STACK_PLACE, STACK_SETTLE, STACK_ACTIVE, STACK_COOLDOWN, STACK_ARMED }
new stackCount[33],stackPhase[33],Float:stackDue[33],Float:stackWarn[33],Float:stackEnd[33]
new bool:needsTop[33],bool:followPlayerJump[33],bool:jumpHeld[33],stackOrder[33],stackGap10[33]
// Multi-jump targets and confirmed engine takeoffs for this relay.
new jumpLimit[PAIRS],stackDone[PAIRS],again10[PAIRS],catch10[PAIRS]
new Float:contactSince[PAIRS],Float:firstTakeoff[PAIRS]
new const stackOrders[][]={"底层先跳","上层先跳"}
bool:stackLayout(id){ return layout[id]==LAYOUT_STACK || layout[id]==LAYOUT_HEADRUN || layout[id]==LAYOUT_CUSTOM; }
bool:headLayout(id){ return layout[id]==LAYOUT_HEADRUN || layout[id]==LAYOUT_CUSTOM; }
groupTotal(id){
    new total
    for(new k=id;k<=id+LAST_LANE;k+=32) if(bot[k]) total++
    return total
}
totalBots(){
    new count
    for(new p=1;p<PAIRS;p++) if(bot[p]) count++
    return count
}
botCap(){
    new n=get_pcvar_num(limit)
    return n<=0?max(0,maxp-1):clamp(n,0,max(0,maxp-1))
}
capacity(id){
    new current=groupTotal(id)
    return max(current,min(MAX_BOTS,min(maxp-get_playersnum(1)+current,botCap()-totalBots()+current)))
}
resetLayer(p){
    layerRole[p]=ROLE_AUTO
    back10[p]=0
    backEdited[p]=false
    side10[p]=yawOffset[p]=0
    headDist10[p]=40
}
plannedRole(id,i){
    if(layout[id]==LAYOUT_STACK) return ROLE_RELAY
    new p=id+i*32
    if(layout[id]==LAYOUT_CUSTOM && layerRole[p]!=ROLE_AUTO) return layerRole[p]
    return i==partners[id]-1?ROLE_RUN:ROLE_HOLD
}
Float:layerYaw(id,i,Float:yaw){
    return layout[id]==LAYOUT_CUSTOM?yaw+float(yawOffset[id+i*32]):yaw
}

public plugin_precache(){
    stockT=precache_model("models/player/leet/leet.mdl")
    stockCT=precache_model("models/player/urban/urban.mdl")
}
public plugin_init(){
    register_plugin("HNS Boot Trainer","0.2 Beta","LINNA")
    log_amx("[BOOT] loaded version 0.2 Beta training_only=1")
    register_menucmd(register_menuid("BootTraining271"),1023,"choose")
    register_clcmd("boot_group","groupCmd")
    register_clcmd("boot_count","countCmd")
    register_clcmd("boot_more","moreCmd")
    register_clcmd("boot_layer","layerCmd")
    register_clcmd("boot","openMenu")
    register_clcmd("say /boot","openMenu")
    register_clcmd("say_team /boot","openMenu")
    register_clcmd("say boot","openMenu")
    register_clcmd("boot_jump","start")
    register_clcmd("boot_reset","resetCmd")
    register_clcmd("boot_del","delCmd")
    register_forward(FM_CmdStart,"inputCmd")
    register_forward(FM_StartFrame,"frame")
    register_forward(FM_AddToFullPack,"visiblePack",1)
    register_event("HLTV","roundStart","a","1=0","2=0")
    limit=register_cvar("boot_limit","0")
    aimRange=register_cvar("boot_aim_range","768")
    admins=register_cvar("boot_admin","0")
    syncHud=CreateHudSyncObj()
    maxp=get_maxplayers()
    set_task(0.25,"refreshModels",502,_,_,"b")
    set_task(0.10,"display",501,_,_,"b")
}
public plugin_cfg(){
    log_amx("[BOOT] 0.2 Beta active training_only=1 training=%d",isTrainingMode())
}
defaults(id){
    for(new k=id;k<=id+LAST_LANE;k+=32){
        speed[k]=250
        distance10[k]=200
        freeRun[k]=fixedRun[k]=false
        runLength10[k]=640
        jumpKind[k]=NORMAL
        dbHeight[k]=15
        wall[k]=false
        resetRepeat(k)
        resetLayer(k)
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
    englishHud[id]=false
    mirror[id]=true
}
public client_putinserver(id){
    defaults(id)
    partners[id]=1
    stackCount[id]=0
    stackPhase[id]=STACK_IDLE
    stackWarn[id]=0.0
    geometryDirty[id]=false
    settleFails[id]=0
    jumpHeld[id]=false
    focus[id]=0
    coarse[id]=false
    for(new k=id;k<=id+LAST_LANE;k+=32){
        taps[k]=attempts[k]=stackDone[k]=stableModelIndex[k]=0
        modelRetry[k]=0.0
        spawnFails[k]=0
        checkSpawn[k]=0.0
        nextCreate[k]=takeoff[k]=duration[k]=jumpSpeed[k]=0.0
        pressed[k]=placed[k]=newlyCreated[k]=false
    }
}
public client_disconnected(id){
    if(owner[id]){
        new p=owner[id]
        owner[id]=0
        bot[p]=0
        phase[p]=NONE
    }
    for(new k=id;k<=id+LAST_LANE;k+=32) removeBot(k)
    stackCount[id]=0
}
public plugin_end(){
    for(new p=1;p<PAIRS;p++) if(bot[p]) removeBot(p)
}
removeBot(p){
    new b=bot[p]
    if(!b) return
    bot[p]=phase[p]=taps[p]=stableModelIndex[p]=0
    modelRetry[p]=0.0
    newlyCreated[p]=false
    owner[b]=0
    if(is_user_connected(b) && is_user_bot(b) && get_user_userid(b)>0)
        server_cmd("kick #%d",get_user_userid(b))
}
public roundStart(){
    if(!isTrainingMode()) return
    for(new id=1;id<=maxp;id++) if(stackCount[id]>1) stackReset(id,get_gametime()+0.65)
    for(new p=1;p<PAIRS;p++) if(bot[p]){
        phase[p]=SETUP
        deadline[p]=get_gametime()+0.65
        taps[p]=0
    }
}
bool:isTrainingMode(){
#if defined BOOT_HNSM
    return bool:hnsm_in_training()
#else
    return hns_get_mode() == MODE_TRAINING
#endif
}
bool:allowed(p){
    if(!is_user_connected(p) || is_user_bot(p)) return false
    if(!isTrainingMode()){
        client_print(PERSON(p),print_chat,"[BOOT] 只有训练模式才能使用训练人机。")
        log_amx("[BOOT] denied non-training id=%d training=%d",p,isTrainingMode())
        return false
    }
    if(get_pcvar_num(admins) && !(get_user_flags(p)&ADMIN_KICK)){
        client_print(PERSON(p),print_chat,"[BOOT] 仅管理员可以使用。")
        return false
    }
    return true
}
enum { MAIN, POINT, OPTIONS, ACTION, CLOCKS, PANEL, TOOLS, EDITOR, SIZESEL, KIND, RELAY, REPEAT, LAYER, FORMATION, CUSTOMCOUNT, RUNCONFIG }
new const pages[][]={"训练","放置陪练","训练设置","跳跃动作","计时","HUD 显示","陪练管理","数值微调","训练人数","选择跳法","叠人接力","二次起跳","单层设置","训练队形","自定义人数","助跑设置"}
new const styles[][]={"冰蓝","薄荷","琥珀","紫罗兰"}
new const places[][]={"右上偏中","左上","上方居中","右下"}
new const views[][]={"关闭","精简","详细"}
new const fields[][]={"起跳边距","助跑速度","启动等待","普通复位","双击间隔","额外等待","松蹲高度","队形间距","顶墙复位","层间等待","接触后等待","再接触超时","头顶后移","横向偏移","头顶起跳边距","朝向偏移","固定助跑距离"}
new const low[]={10,100,0,5,2,0,1,48,0,1,0,5,-120,-120,5,-180,0},high[]={1000,250,100,100,8,30,80,128,30,20,20,50,240,120,200,180,5120}
new const standard[]={200,250,3,30,4,0,15,56,1,1,0,20,120,0,40,0,640}
new pageOf[33],editing[33],activeKeys[33],bool:editorLayer[33]
slot(id){ return id+focus[id]*32; }
bool:busy(id){
    for(new k=id;k<=id+LAST_LANE;k+=32)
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
    for(new k=id;k<=id+LAST_LANE;k+=32){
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
        case 12: return backEdited[slot(id)]?back10[slot(id)]:(plannedRole(id,focus[id])==ROLE_RUN?120:0)
        case 13: return side10[slot(id)]
        case 14: return headDist10[slot(id)]
        case 15: return yawOffset[slot(id)]
        case 16: return runLength10[slot(id)]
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
        case 12:{ back10[slot(id)]=value; backEdited[slot(id)]=true; geometryDirty[id]=true; }
        case 13:{ side10[slot(id)]=value; geometryDirty[id]=true; }
        case 14: headDist10[slot(id)]=value
        case 15:{ yawOffset[slot(id)]=value; geometryDirty[id]=true; }
        case 16: runLength10[slot(id)]=value
    }
}
formatValue(f,value,s[],n){
    if(f==15) formatex(s,n,"%d deg",value)
    else if(f==7) formatex(s,n,"%d u",value)
    else if(f==0 || f==6 || f==16 || (f>=12 && f<=14)) formatex(s,n,"%.1f u",value*0.1)
    else if(f==1) formatex(s,n,"%d u/s",value)
    else formatex(s,n,"%.1f 秒",value*0.1)
}
parentOf(id,page){
    switch(page){
        case KIND: return jumpParent[id]
        case EDITOR:{
            if(editing[id]==16) return RUNCONFIG
            if(editing[id]>=12 || (editing[id]==1 && editorLayer[id])) return LAYER
            if(editing[id]>=10) return REPEAT
            return (editing[id]==9 || (editing[id]==5 && partners[id]>1 && stackLayout(id)))?RELAY:(editing[id]==7?OPTIONS:((editing[id]<2 || editing[id]==5 || editing[id]==6)?ACTION:CLOCKS))
        }
        case REPEAT: return RELAY
        case LAYER,FORMATION: return POINT
        case CUSTOMCOUNT: return SIZESEL
        case RUNCONFIG: return ACTION
        case ACTION,CLOCKS,PANEL,SIZESEL,RELAY: return OPTIONS
    }
    return MAIN
}
// The engine displays one menu at a time per player. Build each menu synchronously.
new board[512],used,keys
line(const fmt[],any:...){
    if(used>=charsmax(board)-1) return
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
        new total=groupTotal(id)
        line("\d%d人训练  陪练 %d/%d  等待 %.1f秒",partners[id]+1,total,partners[id],delay10[id]*0.1)
    }else if(page==POINT || page==ACTION || page==TOOLS || page==KIND || page==RELAY || page==REPEAT || page==LAYER || (page==EDITOR && (f<2 || f==5 || f==6 || f>=10))){
        line("\d第%d层 %s  %s",focus[id]+1,letters[focus[id]],bot[p]?"已放置":"未放置")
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
            row(1,"记录脚下",placed[partners[id]>1 && layout[id]!=LAYOUT_SINGLE?id:p]?"已记录":"")
            if(partners[id]>1 && headLayout(id)) row(2,"单层设置")
            else if(partners[id]>1 && stackLayout(id)) row(2,"叠人接力")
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
            if(partners[id]>1){
                if(headLayout(id) && stackCount[id]>1) row(5,"应用本组调整")
                row(7,"放置方式",layoutName[layout[id]])
                if(stackCount[id]>1) row(6,"登上顶层")
            }
        }
        case KIND:{
            for(new i=0;i<4;i++) row(i+1,jumpName[i],jumpKind[p]==i?"当前":"")
            line("")
            if(partners[id]>1) row(5,"应用当前跳法到全组")
            line("\d顶头跳含薄板传送辅助")
        }
        case OPTIONS:{
            new countText[24]
            formatex(countText,charsmax(countText),"%d 人",partners[id]+1)
            row(1,"训练人数",countText)
            row(2,"跳跃动作")
            row(3,"计时设置")
            row(4,"HUD 显示",views[detail[id]])
            row(5,"松蹲技巧提示",monitor[id]?"开":"关")
            if(partners[id]>1){
                if(!stackLayout(id)) fieldRow(id,6,7)
                row(7,"叠人接力")
            }
        }
        case SIZESEL:{
            row(1,"双人跳","你 + A")
            row(2,"三人跳","B 站在 A 头上")
            row(3,"四人跳","3 名陪练")
            row(4,"五人跳","4 名陪练")
            row(5,"六人跳","5 名陪练")
            row(6,"七人跳","6 名陪练")
            row(7,"自定义人数","不限预设")
            line("^n\d人数包括你自己")
        }
        case CUSTOMCOUNT:{
            line("\w目标 %d人  当前 %d名  可用 %d名",partners[id]+1,groupTotal(id),capacity(id))
            row(1,"减少一名")
            row(2,"增加一名")
            row(3,"减少五名")
            row(4,"增加五名")
            line("")
            row(5,"设为当前最大")
            row(6,"原地追加一层")
            row(7,"按目标一键生成")
        }
        case ACTION:{
            row(1,"切换跳法",jumpName[jumpKind[p]])
            fieldRow(id,2,5)
            if(!wall[p]){
                fieldRow(id,3,0)
                fieldRow(id,4,1)
                line("")
                row(5,"恢复距离与速度")
                row(7,"助跑方式",freeRun[p]?"固定距离":"自动适应")
                if(jumpKind[p]==DUCKBUG) fieldRow(id,6,6)
            }else if(jumpKind[p]==HEADBOOST) line("^n\d站在陪练头上，面向薄板下方")
            else line("^n\d等待结束后原地跳一次")
        }
        case RUNCONFIG:{
            row(1,"助跑方式",freeRun[p]?"固定距离":"自动适应")
            fieldRow(id,2,16)
            line("")
            line("\d自动：有边缘按边距，无边缘按距离。")
            line("\d固定：不检测边缘，按距离起跳。")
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
        case FORMATION:{
            row(1,"垂直接力","分层跳跃")
            row(2,"横排独立")
            row(3,"前后独立")
            row(4,"单个放置")
            line("")
            row(5,"头顶助跑","下层固定")
            row(6,"自定义叠层","单层微调")
        }
        case LAYER:{
            new value[40]
            formatex(value,charsmax(value),"%s / %s",roleName[layerRole[p]],roleName[plannedRole(id,focus[id])])
            row(1,"本层角色",value)
            if(focus[id]){ fieldRow(id,2,12); fieldRow(id,3,13); }
            if(focus[id]==partners[id]-1){ fieldRow(id,4,14); fieldRow(id,5,1); }
            fieldRow(id,6,15)
            row(7,"恢复本层默认")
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
            formatValue(f,f==12?(plannedRole(id,focus[id])==ROLE_RUN?120:0):standard[f],base,charsmax(base))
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
            row(5,"HUD 语言",englishHud[id]?"English":"中文")
        }
        case TOOLS:{
            row(1,"跟随皮肤",mirror[id]?"开":"关")
            row(2,"刷新皮肤")
            row(3,"清零统计")
            row(4,"恢复训练参数")
            if(groupTotal(id)){
                line("")
                if(bot[p]) row(5,"\r移除当前陪练",letters[focus[id]])
                if(partners[id]>1) row(6,"\r移除全部陪练")
            }
        }
    }
    line("")
    if(partners[id]>1 && (page==POINT || page==ACTION || page==RUNCONFIG || page==TOOLS || page==RELAY || page==REPEAT || page==LAYER))
        row(8,"切换陪练",letters[(focus[id]+1)%partners[id]])
    if(page!=MAIN){
        keys|=MENU_KEY_9
        line("\y9.  \w返回    \d%s",pages[parentOf(id,page)])
    }
    line("\y0.  \d关闭")
    activeKeys[id]=keys
    show_menu(id,keys,board,-1,"BootTraining271")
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
    if(busy(id) && (page==POINT || page==ACTION || page==RUNCONFIG || page==KIND || page==EDITOR || page==SIZESEL || page==RELAY || page==REPEAT || page==LAYER || page==FORMATION || page==CUSTOMCOUNT || (page==CLOCKS && n==5) || (page==TOOLS && n<=4))){
        client_print(id,print_chat,"[BOOT] 请先复位（主菜单 3），或等待本轮结束。")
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
                if(partners[id]>1 && headLayout(id)) page=LAYER
                else if(partners[id]>1 && stackLayout(id)) page=RELAY
                else{ jumpParent[id]=POINT; page=KIND; }
            }
            else if(n==7) page=FORMATION
            else if(n==6 && stackCount[id]>1){ mountTop(id); return PLUGIN_HANDLED; }
            else if(n==5 && headLayout(id) && stackCount[id]>1){
                new Float:a[3]
                xsCopy(home[id],a)
                if(placeGroup(id,a,groupYaw[id])) return PLUGIN_HANDLED
            }else if(placeBot(id,p,n)) return PLUGIN_HANDLED
        }
        case OPTIONS:{
            switch(n){
                case 1: page=SIZESEL
                case 2: page=partners[id]>1 && headLayout(id)?LAYER:(partners[id]>1 && stackLayout(id)?RELAY:ACTION)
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
            if(n==7) page=CUSTOMCOUNT
            else { if(setCount(id,n,true)) page=OPTIONS; }
        }
        case CUSTOMCOUNT:{
            if(n==6){ moreCmd(id); return PLUGIN_HANDLED; }
            if(n==7){ groupCmd(id); return PLUGIN_HANDLED; }
            new amount=partners[id]
            switch(n){
                case 1: amount--
                case 2: amount++
                case 3: amount-=5
                case 4: amount+=5
                case 5: amount=capacity(id)
            }
            setCount(id,clamp(amount,1,MAX_BOTS),false)
        }
        case ACTION:{
            editorLayer[id]=false
            if(n==1){ jumpParent[id]=ACTION; page=KIND; }
            else if(n==6){ editing[id]=6; coarse[id]=false; page=EDITOR; }
            else if(n==5){ distance10[p]=200; speed[p]=250; runLength10[p]=640; freeRun[p]=false; }
            else if(n==7) page=RUNCONFIG
            else{ editing[id]=n==2?5:n-3; coarse[id]=false; page=EDITOR; }
        }
        case RUNCONFIG:{
            if(n==1) freeRun[p]=!freeRun[p]
            else if(n==2){ editing[id]=16; coarse[id]=false; page=EDITOR; }
        }
        case RELAY:{
            if(n==1) stackOrder[id]=(stackOrder[id]+1)%2
            else if(n==2){ editing[id]=9; coarse[id]=false; page=EDITOR; }
            else if(n==3) needsTop[id]=!needsTop[id]
            else if(n==4) followPlayerJump[id]=!followPlayerJump[id]
            else if(n==5){ editing[id]=5; coarse[id]=false; page=EDITOR; }
            else if(n==6){
                stackOrder[id]=1; stackGap10[id]=1; needsTop[id]=false; followPlayerJump[id]=false;
                for(new k=id;k<=id+LAST_LANE;k+=32){ gap10[k]=0; resetRepeat(k); }
            }
            else if(n==7) page=REPEAT
        }
        case REPEAT:{
            if(n==1) jumpLimit[p]=3-jumpLimit[p]
            else if(n==4) resetRepeat(p)
            else{ editing[id]=n==2?10:11; coarse[id]=false; page=EDITOR; }
        }
        case FORMATION:{
            layout[id]=n-1
            page=POINT
        }
        case LAYER:{
            if(n==1){
                layout[id]=LAYOUT_CUSTOM
                layerRole[p]=(layerRole[p]+1)%4
                geometryDirty[id]=true
            }else if(n==7){ resetLayer(p); geometryDirty[id]=true; }
            else{
                if(n==2 || n==3 || n==6) layout[id]=LAYOUT_CUSTOM
                editing[id]=n==2?12:(n==3?13:(n==4?14:(n==5?1:15)))
                editorLayer[id]=true
                coarse[id]=false
                page=EDITOR
            }
        }
        case CLOCKS:{
            if(n==5) resetTimes(id)
            else{ editing[id]=n==4?8:n+1; coarse[id]=false; page=EDITOR; }
        }
        case EDITOR:{
            new f=editing[id],delta=coarse[id]?10:1
            if(n==4) coarse[id]=!coarse[id]
            else if(n==3){
                if(f==12){ backEdited[p]=false; back10[p]=0; geometryDirty[id]=true; }
                else setValue(id,f,standard[f])
            }
            else setValue(id,f,readValue(id,f)+(n==1?-delta:delta))
        }
        case PANEL:{
            switch(n){
                case 1: detail[id]=(detail[id]+1)%3
                case 2: theme[id]=(theme[id]+1)%4
                case 3: corner[id]=(corner[id]+1)%4
                case 4:{ detail[id]=2; theme[id]=corner[id]=0; englishHud[id]=false; }
                case 5: englishHud[id]=!englishHud[id]
            }
            ClearSyncHud(id,syncHud)
        }
        case TOOLS:{
            if(n==1) mirror[id]=!mirror[id]
            if(n==4) defaults(id)
            if(n==5) removeBot(p)
            for(new k=id;k<=id+LAST_LANE;k+=32){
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
bool:setCount(id,n,bool:preset){
    if(n<1 || n>MAX_BOTS || (n>capacity(id) && n>groupTotal(id))){
        client_print(id,print_chat,"[BOOT] 服务器最多还能容纳本组 %d 名陪练，请检查空槽和 boot_limit。",capacity(id))
        return false
    }
    if(preset) layout[id]=n>=4?LAYOUT_HEADRUN:LAYOUT_STACK
    else if(n>1 && partners[id]==1) layout[id]=LAYOUT_HEADRUN
    for(new i=n;i<partners[id];i++) removeBot(id+i*32)
    if(stackCount[id]>n){
        stackCount[id]=n>1?n:0
        if(stackCount[id]>1){ settleFails[id]=0; stackReset(id,get_gametime()+0.1); }
        else if(bot[id]) returnHome(id)
    }
    partners[id]=n
    if(focus[id]>=n) focus[id]=0
    taps[id]=0
    return true
}
public countCmd(id){
    if(!allowed(id)) return PLUGIN_HANDLED
    if(busy(id)){ client_print(id,print_chat,"[BOOT] 请先复位或等待本轮结束。"); return PLUGIN_HANDLED; }
    new arg[16]
    read_argv(1,arg,charsmax(arg))
    new total=str_to_num(arg)
    if(total<2 || total>MAX_BOTS+1) client_print(id,print_chat,"[BOOT] 用法：boot_count 2~32（包含你自己）。")
    else if(setCount(id,total-1,false)) client_print(id,print_chat,"[BOOT] 已设为 %d 人，请一键生成。",total)
    return PLUGIN_HANDLED
}
public layerCmd(id){
    if(!allowed(id)) return PLUGIN_HANDLED
    new arg[12]
    read_argv(1,arg,charsmax(arg))
    new n=str_to_num(arg)
    if(n<1 || n>partners[id]){
        client_print(id,print_chat,"[BOOT] 用法：boot_layer 1~%d（选择陪练层）。",partners[id])
        return PLUGIN_HANDLED
    }
    focus[id]=n-1
    showPage(id,headLayout(id)?LAYER:(stackLayout(id) && partners[id]>1?RELAY:ACTION))
    return PLUGIN_HANDLED
}
public moreCmd(id){
    if(!allowed(id) || !is_user_alive(id)) return PLUGIN_HANDLED
    if(busy(id)){ client_print(id,print_chat,"[BOOT] 请先复位或等待训练完成。"); return PLUGIN_HANDLED; }
    if(!bot[id] || (stackCount[id]>1 && !stackComplete(id)) || (!stackCount[id] && groupTotal(id)!=1)){
        client_print(id,print_chat,"[BOOT] 请先放置一个陪练或一组完整人梯，再追加。")
        return PLUGIN_HANDLED
    }
    new oldCount=partners[id],oldLayout=layout[id],oldFocus=focus[id],n=max(stackCount[id],1)+1
    if(n>MAX_BOTS || n>capacity(id)){
        client_print(id,print_chat,"[BOOT] 无空余玩家槽或已达到服务器人机上限。")
        return PLUGIN_HANDLED
    }
    partners[id]=n
    if(!stackLayout(id) || !stackCount[id]) layout[id]=LAYOUT_HEADRUN
    if(layout[id]==LAYOUT_CUSTOM && layerRole[id+(n-2)*32]==ROLE_RUN){
        client_print(id,print_chat,"[BOOT] 请先把原顶层改为固定支撑或自动。")
        partners[id]=oldCount; layout[id]=oldLayout
        return PLUGIN_HANDLED
    }
    new Float:a[3]
    xsCopy(home[id],a)
    if(!placeGroup(id,a,stackCount[id]>1?groupYaw[id]:heading[id])){
        if(stackCount[id]!=n){ partners[id]=oldCount; layout[id]=oldLayout; focus[id]=oldFocus; }
    }else client_print(id,print_chat,"[BOOT] 已追加一层，现在 %d 名陪练。",n)
    return PLUGIN_HANDLED
}
mountTop(id){
    if(!is_user_alive(id) || (pev(id,pev_flags)&FL_DUCKING) || stackCount[id]<2 || stackPhase[id]!=STACK_IDLE || !stackStable(id)){
        client_print(id,print_chat,"[BOOT] 请站立，并等待整组人梯就绪。")
        return
    }
    new b=bot[id+(stackCount[id]-1)*32],Float:x[3],Float:hi[3],Float:zero[3]
    pev(b,pev_origin,x)
    pev(b,pev_maxs,hi)
    x[2]+=hi[2]+37.0
    if(!room(x,id)){
        client_print(id,print_chat,"[BOOT] 顶层上方没有足够站立空间。")
        return
    }
    set_pev(id,pev_velocity,zero)
    set_pev(id,pev_basevelocity,zero)
    set_pev(id,pev_flags,pev(id,pev_flags)&~FL_ONGROUND)
    set_pev(id,pev_groundentity,0)
    engfunc(EngFunc_SetOrigin,id,x)
}
bool:placeBot(id,p,item){
    if(!isTrainingMode()) return false
    if(!is_user_alive(id)){ client_print(id,print_chat,"[BOOT] 请先进入队伍并复活。"); return false; }
    if(partners[id]>1 && layout[id]!=LAYOUT_SINGLE && item!=5 && item!=6) p=id
    new Float:a[3],Float:x[3]
    pev(id,pev_v_angle,a)
    if(item==6){
        if(bot[p]){
            new Float:d=findEdge(p)
            if(d<0.0) client_print(id,print_chat,"[BOOT] 未检测到边缘，不影响训练；自动按设定助跑距离起跳。")
            else client_print(id,print_chat,"[BOOT] 边缘距离 %.1f 单位；短平台也可起跳。",d)
        }
        else client_print(id,print_chat,"[BOOT] 请先生成当前陪练。")
        return false
    }
    if(item==1){
        if(!(pev(id,pev_flags)&FL_ONGROUND) || (pev(id,pev_flags)&FL_DUCKING)){
            client_print(id,print_chat,"[BOOT] 请站在平整地面，不要蹲下。")
            return false
        }
        pev(id,pev_origin,saved[p])
        saved[p][2]+=1.0
        savedYaw[p]=a[1]
        placed[p]=true
        client_print(id,print_chat,"[BOOT] 已记录，请走开后按 3 生成。")
        return false
    }
    if(item==3){
        if(!placed[p]){ client_print(id,print_chat,"[BOOT] 请先按 1 记录点位。"); return false; }
        xsCopy(saved[p],x)
        a[1]=savedYaw[p]
    }else if(item==5){
        if(!bot[p]){ client_print(id,print_chat,"[BOOT] 请先生成当前陪练。"); return false; }
        xsCopy(home[p],x)
    }else if(!aimFloor(id,x)){
        client_print(id,print_chat,"[BOOT] 请在有效距离内瞄准平整地面。")
        return false
    }
    if(item!=5 && partners[id]>1 && layout[id]!=LAYOUT_SINGLE) return placeGroup(id,x,a[1])
    if(stackCount[id]>1){
        client_print(id,print_chat,"[BOOT] 请先按新队形重新生成整组，再调整单人。")
        return false
    }
    if(!room(x,bot[p])){ client_print(id,print_chat,"[BOOT] 起点被占用、空间不足或有传送触发器，请换位置。"); return false; }
    if(!bot[p] && !createBot(p)) return false
    configureAt(p,x,a[1])
    returnHome(p)
    if(!bot[p]) return false
    if(phase[p]==BLOCKED){ client_print(id,print_chat,"[BOOT] 起点暂时受阻，请让开或换位置。"); return false; }
    client_print(id,print_chat,"[BOOT] 陪练 %s 已配置。%s",letters[lane(p)],partners[id]>1?"全部就绪后双击 E。":"就绪后双击 E。")
    return true
}
xsCopy(const Float:src[3],Float:dst[3]){
    for(new k=0;k<3;k++) dst[k]=src[k]
}
// Validate the entire formation before creating or relocating any client.
bool:floorSlot(Float:x[3],id){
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
    return stackSpace(id,x)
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
    if(!isStackSlot(p) && !wall[p]) planRun(p)
    else{ edge[p]=target[p]=0.0; fixedRun[p]=false; }
    spawnFails[p]=0
}
bool:placeGroup(id,const Float:anchor[3],Float:yaw){
    if(!isTrainingMode()) return false
    new total=partners[id],needed,usedSlots,created[MAX_BOTS],Float:spots[MAX_BOTS][3]
    if(total<1 || total>MAX_BOTS) return false
    for(new p=1;p<PAIRS;p++) if(bot[p]) usedSlots++
    for(new i=0;i<total;i++){
        new k=id+32*i
        if(!bot[k]){
            needed++
            if(nextCreate[k]>get_gametime()){
                client_print(id,print_chat,"[BOOT] 请等待创建冷却结束（2 秒）。")
                return false
            }
        }
    }
    if(usedSlots+needed>botCap() || get_playersnum(1)+needed>maxp){
        client_print(id,print_chat,"[BOOT] 需要 %d 个新槽位，当前最多本组 %d 名。检查服务器人数与 boot_limit。",needed,capacity(id))
        return false
    }
    new bool:vertical=stackLayout(id) && total>1
    if(vertical && !validRoles(id)) return false
    new Float:c=floatcos(yaw,degrees),Float:s=floatsin(yaw,degrees)
    // Anchor stays A. Try right/left, mirrored and single-file layouts.
    new bool:found
    stackFailLayer[id]=-1
    if(vertical) found=stackPositions(id,anchor,spots,total,yaw)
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
            if(!floorSlot(spots[i],id)){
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
        if(vertical && stackFailLayer[id]>=0) client_print(id,print_chat,"[BOOT] 第 %d 层空间被挡或有传送区。请选开阔位置或减少层数。",stackFailLayer[id]+1)
        else client_print(id,print_chat,"[BOOT] 无法放置 %d 名陪练：地面不平或空间不足。",total)
        return false
    }
    for(new i=0;i<total;i++){
        new k=id+32*i
        if(bot[k]) continue
        if(!createBot(k)){
            for(new j=0;j<i;j++) if(created[j]) removeBot(id+j*32)
            client_print(id,print_chat,"[BOOT] 本组创建失败，保留已有陪练。")
            return false
        }
        created[i]=1
    }
    stackCount[id]=vertical?total:0
    settleFails[id]=0
    builtLayout[id]=layout[id]
    groupYaw[id]=yaw
    geometryDirty[id]=false
    for(new i=0;i<total;i++){
        new k=id+i*32
        builtRole[k]=vertical?plannedRole(id,i):ROLE_RELAY
        configureAt(k,spots[i],vertical?layerYaw(id,i,yaw):yaw)
    }
    if(vertical){ stackReset(id,get_gametime()); tickStack(id,get_gametime()); }
    else for(new i=0;i<total;i++) returnHome(id+i*32)
    if(groupTotal(id)<total){
        client_print(id,print_chat,"[BOOT] 有陪练复活或放置失败，已撤销异常人机。请查看提示后重试。")
        return false
    }
    client_print(id,print_chat,vertical?"[BOOT] 已设置 %d 层人梯，等待就绪。":"[BOOT] 已设置 %d 名陪练，全部就绪后双击 E。",total)
    return true
}
public groupCmd(id){
    if(!allowed(id) || !is_user_alive(id)) return PLUGIN_HANDLED
    if(busy(id)){
        client_print(id,print_chat,"[BOOT] 请等待复位，或使用 boot_reset。")
        return PLUGIN_HANDLED
    }
    new Float:x[3],Float:a[3]
    pev(id,pev_v_angle,a)
    if(aimFloor(id,x)) placeGroup(id,x,a[1])
    else client_print(id,print_chat,"[BOOT] 请在有效距离内瞄准平整地面。")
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
            if(d<0.0) client_print(id,print_chat,"[DB] 松蹲：128 单位内无地面。")
            else client_print(id,print_chat,"[DB] %s | 松蹲高度 %.2f | 下落 %.0f | 水平 %.0f",n[2]>0.0 && n[2]<0.9999?"斜坡":"平面",d,-v[2],floatsqroot(v[0]*v[0]+v[1]*v[1]))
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
            client_print(PERSON(p),print_chat,"[DB %s] 松蹲高度 %.2f 单位，下落速度 %.0f。",letters[lane(p)],d,-v[2])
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
        client_print(id,print_chat,"[BOOT] 顶头跳：请站在薄板下方的陪练头顶。")
        return
    }
    if(pev(id,pev_flags)&FL_DUCKING) spot[2]-=18.0
    set_pev(id,pev_velocity,zero)
    set_pev(id,pev_basevelocity,zero)
    set_pev(id,pev_flags,pev(id,pev_flags)&~FL_ONGROUND)
    set_pev(id,pev_groundentity,0)
    engfunc(EngFunc_SetOrigin,id,spot)
    client_print(id,print_chat,"[BOOT] 薄板辅助上顶完成。")
}

bool:aimFloor(p,Float:x[3]){
    new Float:o[3],Float:v[3],Float:end[3],Float:n[3]
    pev(p,pev_origin,o)
    pev(p,pev_view_ofs,v)
    for(new k=0;k<3;k++) o[k]+=v[k]
    pev(p,pev_v_angle,v)
    engfunc(EngFunc_MakeVectors,v)
    global_get(glb_v_forward,v)
    for(new k=0;k<3;k++) end[k]=o[k]+v[k]*float(clamp(get_pcvar_num(aimRange),64,4096))
    engfunc(EngFunc_TraceLine,o,end,IGNORE_MONSTERS,p,0)
    new Float:f
    get_tr2(0,TR_flFraction,f)
    get_tr2(0,TR_vecPlaneNormal,n)
    get_tr2(0,TR_vecEndPos,x)
    x[2]+=37.0
    return f<1.0 && n[2]>0.94
}
bool:teleportZone(const Float:x[3]){
    new ent=-1,Float:lo[3],Float:hi[3]
    while((ent=engfunc(EngFunc_FindEntityByString,ent,"classname","trigger_teleport"))>0){
        if(!pev_valid(ent) || pev(ent,pev_solid)==SOLID_NOT) continue
        pev(ent,pev_absmin,lo)
        pev(ent,pev_absmax,hi)
        if(x[0]+16.0>lo[0] && x[0]-16.0<hi[0] &&
           x[1]+16.0>lo[1] && x[1]-16.0<hi[1] &&
           x[2]+36.0>lo[2] && x[2]-36.0<hi[2]) return true
    }
    return false
}
bool:room(const Float:x[3],skip){
    if(teleportZone(x)) return false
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
// The detected edge is a timing reference, never a prerequisite.
planRun(p){
    fixedRun[p]=freeRun[p]
    if(!fixedRun[p]){
        edge[p]=findEdge(p)
        if(edge[p]<0.0) fixedRun[p]=true
    }
    if(fixedRun[p]){
        edge[p]=float(runLength10[p])*0.1
        target[p]=0.0
    }else{
        // A short runway already inside the requested margin jumps immediately.
        target[p]=float(distance10[p])*0.1
    }
}
bool:createBot(p){
    if(!isTrainingMode()) return false
    new count
    for(new i=1;i<PAIRS;i++) if(bot[i]) count++
    if(count>=botCap() || get_playersnum(1)>=maxp || get_gametime()<nextCreate[p]){
        client_print(PERSON(p),print_chat,"[BOOT] 人机名额不足或创建冷却中（2 秒）。")
        return false
    }
    nextCreate[p]=get_gametime()+2.0
    new name[32],reject[128]
    formatex(name,charsmax(name),"Boot_%d_%s",get_user_userid(PERSON(p)),letters[lane(p)])
    new b=engfunc(EngFunc_CreateFakeClient,name)
    if(!b){ client_print(PERSON(p),print_chat,"[BOOT] 服务器没有空余玩家槽。"); return false; }
    engfunc(EngFunc_FreeEntPrivateData,b)
    if(!dllfunc(MetaFunc_CallGameEntity,"player",b)){
        server_cmd("kick #%d",get_user_userid(b))
        client_print(PERSON(p),print_chat,"[BOOT] 陪练初始化失败。")
        return false
    }
    set_pev(b,pev_flags,pev(b,pev_flags)|FL_FAKECLIENT)
    new info=engfunc(EngFunc_GetInfoKeyBuffer,b)
    engfunc(EngFunc_SetClientKeyValue,b,info,"model","urban")
    engfunc(EngFunc_SetClientKeyValue,b,info,"_vgui_menus","0")
    if(!dllfunc(DLLFunc_ClientConnect,b,name,"127.0.0.1",reject,charsmax(reject))){
        server_cmd("kick #%d",get_user_userid(b))
        client_print(PERSON(p),print_chat,"[BOOT] 服务器拒绝陪练连接：%s",reject)
        return false
    }
    dllfunc(DLLFunc_ClientPutInServer,b)
    set_pev(b,pev_flags,pev(b,pev_flags)|FL_FAKECLIENT)
    bot[p]=b
    newlyCreated[p]=true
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
        modelRetry[p]=0.0
        if(!is_user_alive(b)){
            client_print(PERSON(p),print_chat,"[BOOT] 复活失败，请检查队伍限制和 HNS 插件。")
            removeBot(p)
            return false
        }
    }
    return true
}
returnHome(p){
    phase[p]=BLOCKED
    retry[p]=get_gametime()+0.5
    new b=bot[p]
    if(!b) return
    if(!room(home[p],b)){
        if(newlyCreated[p]){
            client_print(PERSON(p),print_chat,"[BOOT] 生成点被挡，已撤销这个陪练，避免留在地图出生点。")
            removeBot(p)
        }
        return
    }
    new bool:fresh=newlyCreated[p] || !is_user_alive(b) || cs_get_user_team(b)!=cs_get_user_team(PERSON(p))
    if(!prepareBot(p)) return
    if(!room(home[p],b)){
        if(fresh) removeBot(p)
        return
    }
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
    newlyCreated[p]=false
    checkSpawn[p]=get_gametime()+0.6
    lastMove[p]=get_gametime()
    taps[p]=0
}
public refreshModels(){
    if(!isTrainingMode()) return
    for(new k=1;k<PAIRS;k++) if(bot[k] && is_user_alive(bot[k])) copySkin(k)
}
stockIndex(b){ return cs_get_user_team(b)==CS_TEAM_T?stockT:stockCT; }
repairRender(b){
    new effects=pev(b,pev_effects)
    if(effects&EF_NODRAW) set_pev(b,pev_effects,effects&~EF_NODRAW)
    if(pev(b,pev_rendermode)!=kRenderNormal) set_pev(b,pev_rendermode,kRenderNormal)
    if(pev(b,pev_renderfx)!=kRenderFxNone) set_pev(b,pev_renderfx,kRenderFxNone)
    new Float:amt
    pev(b,pev_renderamt,amt)
    if(amt<254.0) set_pev(b,pev_renderamt,255.0)
}
copySkin(p){
    new id=PERSON(p),b=bot[p]
    if(!b || !is_user_alive(b) || !is_user_connected(id)) return
    new desired[64],cur[64],actual[128],path[128]
    new bool:custom
    new index=stockIndex(b)
    copy(desired,charsmax(desired),cs_get_user_team(b)==CS_TEAM_T?"leet":"urban")
    if(mirror[id] && is_user_alive(id)){
        new model[64]
        cs_get_user_model(id,model,charsmax(model))
        // Reject invalid or placeholder names. Never precache a new model mid-map.
        if(model[0] && !equal(model,"player") && contain(model,"/")==-1 && contain(model,"..")==-1){
            formatex(path,charsmax(path),"models/player/%s/%s.mdl",model,model)
            if(file_exists(path)){
                copy(desired,charsmax(desired),model)
                custom=true
                // A direct custom model index can safely be copied only when
                // it is the owner's actual model, not an arbitrary attachment.
                pev(id,pev_model,actual,charsmax(actual))
                new mi=pev(id,pev_modelindex)
                if(mi>0 && equali(actual,path)) index=mi
            }
        }
        set_pev(b,pev_skin,custom?pev(id,pev_skin):0)
        if(custom) set_pev(b,pev_body,pev(id,pev_body))
        else set_pev(b,pev_body,0)
    }else if(mirror[id] && !is_user_alive(id)){
        repairRender(b)
        if(pev(b,pev_modelindex)<=0) set_pev(b,pev_modelindex,stableModelIndex[p]>0?stableModelIndex[p]:index)
        return
    }else{
        set_pev(b,pev_skin,0)
        set_pev(b,pev_body,0)
    }
    cs_get_user_model(b,cur,charsmax(cur))
    new Float:now=get_gametime()
    if(!equal(desired,cur) && now>=modelRetry[p]){
        // cs_set_user_model locks userinfo without blindly looking up an
        // unprecached custom model. Built-in fallback is precached above.
        cs_set_user_model(b,desired,!custom)
        modelRetry[p]=now+1.0
    }
    stableModelIndex[p]=index
    if(pev(b,pev_modelindex)<=0 || (custom && actual[0] && equali(actual,path) && pev(id,pev_modelindex)>0 && pev(b,pev_modelindex)!=index)) set_pev(b,pev_modelindex,index)
    repairRender(b)
}
// Only repair entities already included by the original visibility decision.
// Do not force transmission through walls, change player collision or team.
public visiblePack(es,e,ent,host,hostflags,player,pSet){
    if(!isTrainingMode()) return FMRES_IGNORED
    if(!player || ent<1 || ent>maxp || !owner[ent] || !is_user_alive(ent) || !get_orig_retval()) return FMRES_IGNORED
    new p=owner[ent]
    if(bot[p]!=ent) return FMRES_IGNORED
    if(get_es(es,ES_ModelIndex)<=0) set_es(es,ES_ModelIndex,stableModelIndex[p]>0?stableModelIndex[p]:stockIndex(ent))
    set_es(es,ES_Effects,get_es(es,ES_Effects)&~EF_NODRAW)
    set_es(es,ES_RenderMode,kRenderNormal)
    set_es(es,ES_RenderAmt,255)
    set_es(es,ES_RenderFx,kRenderFxNone)
    return FMRES_IGNORED
}
public resetCmd(id){
    if(allowed(id)){
        taps[id]=0
        if(stackCount[id]>1){ settleFails[id]=0; stackReset(id,get_gametime()); }
        else for(new k=id;k<=id+LAST_LANE;k+=32) if(bot[k]){ spawnFails[k]=0; returnHome(k); }
    }
    return PLUGIN_HANDLED
}
public delCmd(id){
    if(allowed(id)){ for(new k=id;k<=id+LAST_LANE;k+=32) removeBot(k); stackCount[id]=0; }
    return PLUGIN_HANDLED
}
public inputCmd(id,uc,seed){
    if(!isTrainingMode()){
        jumpHeld[id]=false
        pressed[id]=false
        return FMRES_IGNORED
    }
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
    if(partners[id]>1 && stackLayout(id)) return startStack(id)
    if(stackCount[id]>1){
        client_print(id,print_chat,"[BOOT] 请重新生成整组以应用新队形。")
        return PLUGIN_HANDLED
    }
    new last=id+(partners[id]-1)*32
    // Check every partner before arming any of them.
    for(new k=id;k<=last;k+=32){
        if(phase[k]!=READY || !atStart(k)){
            client_print(id,print_chat,"[BOOT] %s 未就绪，请检查起点或复位。",letters[lane(k)])
            return PLUGIN_HANDLED
        }
        if(!wall[k]) planRun(k)
    }
    new Float:now=get_gametime()
    for(new k=id;k<=last;k+=32){
        copySkin(k)
        if(!wall[k] && fixedRun[k] && !freeRun[k])
            client_print(id,print_chat,"[BOOT] %s 无明确边缘，按 %.1f 单位助跑。",letters[lane(k)],edge[k])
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
    if(!isTrainingMode()){
        new bool:anyBots=false
        for(new p=1;p<PAIRS;p++){
            if(bot[p]) anyBots=true
        }
        if(anyBots || g_bModeWasTraining){
            for(new p=1;p<PAIRS;p++) if(bot[p]) removeBot(p)
            for(new id=1;id<=maxp;id++){
                stackCount[id]=0
                stackPhase[id]=STACK_IDLE
                stackWarn[id]=0.0
                stackEnd[id]=0.0
            }
            log_amx("[BOOT] non-training mode cleanup; bots removed")
        }
        g_bModeWasTraining=false
        return
    }
    g_bModeWasTraining=true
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
                if(builtRole[p]==ROLE_RUN && phase[p]==RUNNING) tick=1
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
            if(now>=retry[p] && spawnFails[p]<3) returnHome(p)
            continue
        }
        if(phase[p]==READY && now>=checkSpawn[p]){
            checkSpawn[p]=now+0.5
            if(!atStart(p)){
                spawnFails[p]++
                phase[p]=BLOCKED
                retry[p]=now+0.2
                if(spawnFails[p]>=3){
                    client_print(PERSON(p),print_chat,"[BOOT] %s 连续偏离生成点，可能有地图传送或出生插件。请换位置重新生成。",letters[lane(p)])
                    removeBot(p)
                }
                continue
            }
            spawnFails[p]=0
        }
        if(!is_user_alive(b)){ waitReset(p,now); continue; }
        if(phase[p]==COUNTDOWN && now>=deadline[p]){
            if(!atStart(p)){
                client_print(PERSON(p),print_chat,"[BOOT] 起点发生偏移，正在复位。")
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
    if(teleportZone(x)) return false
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
bool:validRoles(id){
    new active
    for(new i=0;i<partners[id];i++){
        new role=plannedRole(id,i)
        if(role!=ROLE_HOLD) active++
        if(role==ROLE_RUN){
            if(!i || i!=partners[id]-1){
                client_print(id,print_chat,"[BOOT] 助跑陪练必须是人梯最上层。")
                return false
            }
            for(new j=0;j<i;j++) if(plannedRole(id,j)!=ROLE_HOLD){
                client_print(id,print_chat,"[BOOT] 头顶助跑要求下面所有层固定支撑。")
                return false
            }
        }
    }
    if(!active){
        client_print(id,print_chat,"[BOOT] 至少需要一层执行跳跃。")
        return false
    }
    return true
}
bool:stackPositions(id,const Float:anchor[3],Float:spots[MAX_BOTS][3],count,Float:yaw){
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
        if(!i) xsCopy(a,spots[i])
        else{
            xsCopy(spots[i-1],spots[i])
            spots[i][2]+=72.5
            new p=id+i*32
            new Float:back=0.0,Float:side=0.0
            if(layout[id]==LAYOUT_CUSTOM){
                back=float(backEdited[p]?back10[p]:(plannedRole(id,i)==ROLE_RUN?120:0))*0.1
                side=float(side10[p])*0.1
            }else if(plannedRole(id,i)==ROLE_RUN) back=12.0
            new Float:angle=layerYaw(id,i,yaw),Float:c=floatcos(angle,degrees),Float:sn=floatsin(angle,degrees)
            new Float:dx=-back*c-side*sn,Float:dy=-back*sn+side*c
            if(floatabs(dx)>25.0 || floatabs(dy)>25.0){ stackFailLayer[id]=i; return false; }
            spots[i][0]+=dx
            spots[i][1]+=dy
        }
        if(!stackSpace(id,spots[i])){
            stackFailLayer[id]=i
            return false
        }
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
        if(!stackSpace(id,home[k])){
            for(new j=0;j<count;j++) if(newlyCreated[id+j*32]) removeBot(id+j*32)
            return false
        }
    }
    new bool:fresh[MAX_BOTS]
    for(new i=0;i<count;i++){
        new k=id+i*32
        fresh[i]=newlyCreated[k] || !is_user_alive(bot[k]) || cs_get_user_team(bot[k])!=cs_get_user_team(id)
        if(!prepareBot(k)){
            for(new j=0;j<i;j++) if(fresh[j]) removeBot(id+j*32)
            return false
        }
    }
    for(new i=0;i<count;i++) if(!stackSpace(id,home[id+i*32])){
        for(new j=0;j<count;j++) if(fresh[j]) removeBot(id+j*32)
        return false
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
        stackNotice(id,"[BOOT] 有陪练掉线或生成失败，请重新生成整组。",now)
        return
    }
    switch(stackPhase[id]){
        case STACK_PLACE:{
            if(now<stackDue[id] || settleFails[id]>=3) return
            if(restoreStack(id)){
                stackPhase[id]=STACK_SETTLE
                stackDue[id]=now+0.3+float(min(stackCount[id],10))*0.025
            }else{
                stackMark(id,BLOCKED)
                stackDue[id]=now+0.5
                stackNotice(id,"[BOOT] 人梯位置受阻，请让开叠人区域并检查碰撞。",now)
            }
        }
        case STACK_SETTLE:{
            if(now<stackDue[id]) return
            if(stackStable(id)){
                stackMark(id,READY)
                stackPhase[id]=STACK_IDLE
                settleFails[id]=0
            }else{
                stackMark(id,BLOCKED)
                stackPhase[id]=STACK_PLACE
                stackDue[id]=now+0.5
                settleFails[id]++
                if(settleFails[id]>=3){
                    client_print(id,print_chat,"[BOOT] 连续无法稳定叠人，已移除异常整组；检查传送、同队穿透或出生插件。")
                    for(new i=0;i<stackCount[id];i++) removeBot(id+i*32)
                    stackCount[id]=0
                }else stackNotice(id,"[BOOT] 人梯未站稳，请检查同队碰撞和地图传送。",now)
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
                stackNotice(id,"[BOOT] 人梯位置偏移，请重新启动。",now)
            }else if(now>stackEnd[id]){
                stackMark(id,READY)
                stackPhase[id]=STACK_IDLE
                client_print(id,print_chat,"[BOOT] 等待跳跃超时，请重新双击 E。")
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
            stackDue[id]=now+float(runGroup(id)?reset10[id]:wallReset10[id])*0.1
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
    if(stackCount[id]!=partners[id] || geometryDirty[id] || builtLayout[id]!=layout[id] || stackPhase[id]!=STACK_IDLE || !stackStable(id)){
        client_print(id,print_chat,"[BOOT] 请重新生成或应用整组调整，等待所有层就绪。")
        return PLUGIN_HANDLED
    }
    if(!validRoles(id)) return PLUGIN_HANDLED
    for(new i=0;i<stackCount[id];i++){
        new k=id+i*32
        if(builtRole[k]!=plannedRole(id,i)){
            client_print(id,print_chat,"[BOOT] 角色已修改，请应用整组调整。")
            return PLUGIN_HANDLED
        }
        if(builtRole[k]==ROLE_RUN){
            edge[k]=headEdge(k)
            target[k]=float(headDist10[k])*0.1
            // Stack stability already confirms head contact. If the
            // runner starts inside the margin, jump without extra runway.
            fixedRun[k]=false
        }
    }
    new top=bot[id+(stackCount[id]-1)*32]
    if(needsTop[id] && !onHead(id,top)){
        client_print(id,print_chat,"[BOOT] 请站在最上层陪练头顶，再双击 E。")
        return PLUGIN_HANDLED
    }
    new Float:now=get_gametime()
    if(followPlayerJump[id]){
        for(new k=id;k<id+stackCount[id]*32;k+=32) stackDone[k]=0
        stackMark(id,COUNTDOWN)
        stackPhase[id]=STACK_ARMED
        stackDue[id]=now+float(delay10[id])*0.1
        stackEnd[id]=stackDue[id]+8.0
        client_print(id,print_chat,"[BOOT] 已准备，倒计时后按跳跃键启动接力。")
    }else scheduleStack(id,now,true)
    return PLUGIN_HANDLED
}
scheduleStack(id,Float:now,bool:applyDelay){
    new base=applyDelay?delay10[id]:0,previous=-100,active
    for(new order=0;order<stackCount[id];order++){
        new i=stackOrder[id]==0?order:stackCount[id]-1-order,k=id+i*32
        if(builtRole[k]==ROLE_HOLD){
            stackDone[k]=0
            phase[k]=RETURNING
            lastMove[k]=now
            continue
        }
        new scheduled=max(base+gap10[k]+stackGap10[id]*active,previous+stackGap10[id])
        active++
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
    return !lane(p) || builtRole[p-32]==ROLE_HOLD || stackDone[p-32]>0
}
relayPredecessor(p){
    new id=PERSON(p),i=lane(p)
    if(stackOrder[id]==0){
        for(new j=i-1;j>=0;j--) if(builtRole[id+j*32]!=ROLE_HOLD) return id+j*32
    }else{
        for(new j=i+1;j<stackCount[id];j++) if(builtRole[id+j*32]!=ROLE_HOLD) return id+j*32
    }
    return 0
}
Float:headEdge(p){
    if(!lane(p)) return -1.0
    new b=bot[p-32],Float:o[3],Float:lo[3],Float:hi[3]
    if(!b || !is_user_alive(b)) return -1.0
    pev(b,pev_origin,o)
    pev(b,pev_mins,lo)
    pev(b,pev_maxs,hi)
    new Float:dist=999.0
    for(new axis=0;axis<2;axis++){
        if(floatabs(dir[p][axis])<0.0001) continue
        new Float:bound=o[axis]+(dir[p][axis]>0.0?hi[axis]:lo[axis])
        dist=floatmin(dist,(bound-home[p][axis])/dir[p][axis])
    }
    return dist
}
bool:headSupportsStable(p){
    new id=PERSON(p)
    for(new k=id;k<p;k+=32){
        if(builtRole[k]!=ROLE_HOLD || !atStart(k)) return false
        if(k!=id && !relayContact(k,bot[k])) return false
    }
    return true
}
bool:runGroup(id){
    return stackCount[id]>1 && builtRole[id+(stackCount[id]-1)*32]==ROLE_RUN
}
bool:moveStackBot(p,b,dt,Float:now){
    new id=PERSON(p),Float:a[3],Float:walk,buttons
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
                client_print(id,print_chat,"[BOOT] %s：前一层未成功起跳。",letters[lane(p)])
            }
        }else{
            // Enforce the gap after the predecessor ACTUALLY takes off,
            // not only after the planned command time.
            if(prev) deadline[p]=floatmax(deadline[p],firstTakeoff[prev]+float(stackGap10[id])*0.1)
            if(now>=deadline[p]){
                if(!relayContact(p,b)){
                    // A lower tier can move the start away. Give a small window for real contact.
                    if(now-deadline[p]>0.15){
                        client_print(id,print_chat,"[BOOT] %s 未踩住下一层，请调整接力时间。",letters[lane(p)])
                        phase[p]=RETURNING
                    }
                }else if(builtRole[p]==ROLE_RUN){
                    phase[p]=RUNNING
                    deadline[p]=now+2.0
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
            client_print(id,print_chat,"[BOOT] %s 第 %d/%d 跳未获得踩头接触，请调整时序。",letters[lane(p)],stackDone[p]+1,jumpLimit[p])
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
    if(stackPhase[id]==STACK_ACTIVE && builtRole[p]==ROLE_RUN){
        if(phase[p]==RUNNING){
            new Float:x[3],Float:v[3]
            pev(b,pev_origin,x)
            pev(b,pev_velocity,v)
            new Float:left=remaining(p,x),Float:rate=floatmax(0.0,v[0]*dir[p][0]+v[1]*dir[p][1])
            if(!headSupportsStable(p) || !relayContact(p,b) || now>deadline[p]){
                phase[p]=RETURNING
                client_print(id,print_chat,"[BOOT] 头顶助跑中断，请调整偏移或起跳边距。")
            }else{
                walk=float(speed[p])
                buttons=IN_FORWARD
                if(left<=target[p]+rate*float(dt)*0.0005){
                    takeoff[p]=left
                    jumpSpeed[p]=rate
                    buttons|=IN_JUMP
                    phase[p]=LIFT
                    deadline[p]=now+0.35
                }
            }
        }else if(phase[p]==LIFT || phase[p]==FLYING){
            walk=float(speed[p])
            buttons=IN_FORWARD
        }
    }
    set_pev(b,pev_maxspeed,float(speed[p]))
    engfunc(EngFunc_RunPlayerMove,b,a,walk,0.0,0.0,buttons,0,dt)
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
            if(builtRole[p]!=ROLE_RUN && stackDone[p]<jumpLimit[p]){
                phase[p]=RECONTACT
                contactSince[p]=repeatContact(p,b)?now:-1.0
                deadline[p]=now+float(catch10[p])*0.1
            }else phase[p]=RETURNING
        }else if((phase[p]==LIFT || phase[p]==FLYING) && now>=deadline[p]){
            phase[p]=RETURNING
            client_print(id,print_chat,"[BOOT] %s 起跳受阻或超时（%d/%d）。",letters[lane(p)],stackDone[p],builtRole[p]==ROLE_RUN?1:jumpLimit[p])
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
        if(now>deadline[p] || floatabs(dx*dir[p][1]-dy*dir[p][0])>12.0 || !(pev(b,pev_flags)&FL_ONGROUND)){
            client_print(PERSON(p),print_chat,"[BOOT] 助跑中断，请检查道路、冻结时间或碰撞。")
            waitReset(p,now)
            return false
        }
        walk=float(speed[p])
        buttons=IN_FORWARD
        if(left<=target[p]+rate*float(dt)*0.0005){
            jumpSpeed[p]=rate
            buttons|=IN_JUMP
            takeoff[p]=fixedRun[p]?floatmax(0.0,edge[p]-left):left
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
            client_print(PERSON(p),print_chat,"[DB %s] 未成功松蹲，请尝试其他坡道或高度。",letters[lane(p)])
        duration[p]=now-airStart[p]
        new Float:zero[3]
        set_pev(b,pev_velocity,zero)
        waitReset(p,now)
        return false
    }else if((phase[p]==LIFT || phase[p]==FLYING) && now>=deadline[p]){
        client_print(PERSON(p),print_chat,"[BOOT] 起跳或落地超时。")
        waitReset(p,now)
        return false
    }
    return true
}
new const rgb[][]={{99,207,255},{90,242,182},{255,188,76},{203,166,255}}
new const Float:posX[]={0.715,0.04,-1.0,0.715}
new const Float:posY[]={0.155,0.155,0.09,0.62}
new const labelsCN[][]={"关闭","生成","就绪","助跑","起跳","腾空","复位","受阻","准备","等待踩头"}
hudRowEnglish(p,Float:now,line[],n){
    new id=PERSON(p),mode[32],info[64],bar[13]
    if(!bot[p]){
        formatex(line,n,"%s   /   Place partner",letters[lane(p)])
        return
    }
    if(isStackSlot(p) && builtRole[p]==ROLE_HOLD) copy(mode,charsmax(mode),"SUPPORT")
    else if(isStackSlot(p) && builtRole[p]==ROLE_RUN) formatex(mode,charsmax(mode),"HEAD RUN %d/1",stackDone[p])
    else if(isStackSlot(p)) formatex(mode,charsmax(mode),"STACK %d/%d",stackDone[p],jumpLimit[p])
    else if(jumpKind[p]==DUCKBUG) copy(mode,charsmax(mode),"DB")
    else if(jumpKind[p]==HEADBOOST) copy(mode,charsmax(mode),"HEAD")
    else if(wall[p]) copy(mode,charsmax(mode),"WALL")
    else if(fixedRun[p]) formatex(mode,charsmax(mode),"RUN %.1fu",edge[p])
    else formatex(mode,charsmax(mode),"EDGE %.1fu",distance10[p]*0.1)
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
            if(isStackSlot(p) && stackPhase[id]==STACK_ACTIVE) copy(info,charsmax(info),builtRole[p]==ROLE_HOLD?"Holding":"Wait for group")
            else formatex(info,charsmax(info),"Return  %.1fs",rem)
        }
        case RUNNING:{
            new Float:x[3]
            pev(bot[p],pev_origin,x)
            formatex(info,charsmax(info),fixedRun[p] && !isStackSlot(p)?"Run left %.1f u":"Edge %.1f u",remaining(p,x))
        }
        case READY: copy(info,charsmax(info),"Ready")
        case BLOCKED: copy(info,charsmax(info),"Clear start")
        default: copy(info,charsmax(info),labels[phase[p]])
    }
    new len=formatex(line,n,"%s   %s   /   %s",letters[lane(p)],mode,info)
    if(detail[id]<2 || partners[id]>3) return
    if(isStackSlot(p)) formatex(line[len],n-len,"^n#%02d    Air total %.2f s",attempts[p],duration[p])
    else if(wall[p]) formatex(line[len],n-len,"^n#%02d    Single jump    %.2f s",attempts[p],duration[p])
    else if(takeoff[p]>0.0) formatex(line[len],n-len,"^n#%02d    %.2f u    %.0f u/s",attempts[p],takeoff[p],jumpSpeed[p])
    else formatex(line[len],n-len,"^n#%02d    %.1f u    %d u/s",attempts[p],edge[p],speed[p])
}
hudRow(p,Float:now,line[],n){
    new id=PERSON(p),mode[32],info[64],bar[13]
    if(!bot[p]){
        formatex(line,n,"%s   /   尚未生成",letters[lane(p)])
        return
    }
    if(isStackSlot(p) && builtRole[p]==ROLE_HOLD) copy(mode,charsmax(mode),"固定支撑")
    else if(isStackSlot(p) && builtRole[p]==ROLE_RUN) formatex(mode,charsmax(mode),"头顶助跑 %d/1",stackDone[p])
    else if(isStackSlot(p)) formatex(mode,charsmax(mode),"接力 %d/%d",stackDone[p],jumpLimit[p])
    else if(jumpKind[p]==DUCKBUG) copy(mode,charsmax(mode),"松蹲")
    else if(jumpKind[p]==HEADBOOST) copy(mode,charsmax(mode),"顶头")
    else if(wall[p]) copy(mode,charsmax(mode),"顶墙")
    else if(fixedRun[p]) formatex(mode,charsmax(mode),"定距 %.1f单位",edge[p])
    else formatex(mode,charsmax(mode),"边距 %.1f单位",distance10[p]*0.1)
    new Float:rem=floatmax(0.0,deadline[p]-now)
    switch(phase[p]){
        case COUNTDOWN:{
            if(isStackSlot(p) && stackPhase[id]==STACK_ARMED){
                if(now<stackDue[id]) formatex(info,charsmax(info),"准备 %.1f秒",stackDue[id]-now)
                else formatex(info,charsmax(info),"请跳 %.1f秒",floatmax(0.0,stackEnd[id]-now))
            }else if(isStackSlot(p) && stackPhase[id]==STACK_ACTIVE && relayPredecessor(p) && !stackDone[relayPredecessor(p)]){
                copy(info,charsmax(info),"等待接力")
            }else{
                new fill=clamp(floatround(12.0*(1.0-rem/floatmax(0.01,prep[p]))),0,12)
                for(new i=0;i<12;i++) bar[i]=i<fill?'|':'.'
                formatex(info,charsmax(info),"[%s]  %.1f秒",bar,rem)
            }
        }
        case RECONTACT:{
            if(contactSince[p]>=0.0) formatex(info,charsmax(info),"再跳 %.1f秒",floatmax(0.0,float(again10[p])*0.1-(now-contactSince[p])))
            else formatex(info,charsmax(info),"等待踩头 %.1f秒",rem)
        }
        case RETURNING:{
            if(isStackSlot(p) && stackPhase[id]==STACK_ACTIVE) copy(info,charsmax(info),builtRole[p]==ROLE_HOLD?"支撑中":"等待全组")
            else formatex(info,charsmax(info),"复位 %.1f秒",rem)
        }
        case RUNNING:{
            new Float:x[3]
            pev(bot[p],pev_origin,x)
            formatex(info,charsmax(info),fixedRun[p] && !isStackSlot(p)?"剩余 %.1f单位":"边距 %.1f单位",remaining(p,x))
        }
        case READY: copy(info,charsmax(info),"就绪")
        case BLOCKED: copy(info,charsmax(info),"让开起点")
        default: copy(info,charsmax(info),labelsCN[phase[p]])
    }
    new len=formatex(line,n,"%s   %s   /   %s",letters[lane(p)],mode,info)
    if(detail[id]<2 || partners[id]>3) return
    if(isStackSlot(p) && builtRole[p]==ROLE_RUN) formatex(line[len],n-len,"^n边距 %.1f  速度 %.0f",takeoff[p],jumpSpeed[p])
    else if(isStackSlot(p)) formatex(line[len],n-len,"^n#%02d    腾空 %.2f秒",attempts[p],duration[p])
    else if(wall[p]) formatex(line[len],n-len,"^n#%02d    单跳 %.2f秒",attempts[p],duration[p])
    else if(takeoff[p]>0.0) formatex(line[len],n-len,"^n#%02d    %.2f u    %.0f u/s",attempts[p],takeoff[p],jumpSpeed[p])
    else formatex(line[len],n-len,"^n#%02d    %.1f u    %d u/s",attempts[p],edge[p],speed[p])
}
public display(){
    if(!isTrainingMode()) return
    new Float:now=get_gametime()
    for(new id=1;id<=maxp;id++){
        if(!detail[id] || !is_user_connected(id) || !groupTotal(id)) continue
        new text[512],part[160],c=theme[id],loc=corner[id],bool:ready=true
        new readyCount
        for(new i=0;i<partners[id];i++) if(phase[id+i*32]==READY) readyCount++
        ready=readyCount==partners[id]
        new shown
        for(new i=0;i<partners[id];i++){
            if(partners[id]>5 && i!=0 && i!=focus[id] && i!=partners[id]-2 && i!=partners[id]-1) continue
            new k=id+i*32
            if(englishHud[id]) hudRowEnglish(k,now,part,charsmax(part))
            else hudRow(k,now,part,charsmax(part))
            if(shown++) add(text,charsmax(text),partners[id]>3?"^n":"^n^n")
            add(text,charsmax(text),part)
        }
        new Float:y=posY[loc]
        if(loc==3 && partners[id]>=3) y=0.49
        set_hudmessage(rgb[c][0],rgb[c][1],rgb[c][2],posX[loc],y,0,0.0,0.20,0.0,0.0,-1)
        if(englishHud[id]) ShowSyncHudMsg(id,syncHud,"BOOT / %dP %s^nReady %d/%d  %s^n---------------------^n%s",partners[id]+1,stackCount[id]>1?(runGroup(id)?"HEAD RUN":"STACK"):"",readyCount,partners[id],ready?"[ E + E ]":"",text)
        else ShowSyncHudMsg(id,syncHud,"BOOT / %d人 %s^n就绪 %d/%d  %s^n---------------------^n%s",partners[id]+1,stackCount[id]>1?(runGroup(id)?"头顶助跑":"接力"):"",readyCount,partners[id],ready?"[ 双击 E ]":"",text)
    }
}
