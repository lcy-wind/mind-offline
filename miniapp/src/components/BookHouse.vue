<script setup lang="ts">
import { ref, onMounted, onBeforeUnmount, nextTick } from 'vue'
import { request, ApiError } from '../lib/api'
const props=defineProps<{accountId:string}>()
const reading=ref(false), night=ref(false), size=ref(18), progress=ref(0)
const page=ref<HTMLElement|null>(null)
const key='books:last-bus:'+props.accountId
let overflow=''
function track(){
  const v=page.value
  if(!v)return
  progress.value=v.scrollHeight<=v.clientHeight?1:v.scrollTop/(v.scrollHeight-v.clientHeight)
}
function save(){
  try{localStorage.setItem(key,JSON.stringify({size:size.value,night:night.value,progress:progress.value}))}catch{}
}
async function restore(){
  await nextTick()
  const v=page.value
  if(v)v.scrollTop=progress.value*(v.scrollHeight-v.clientHeight)
}
async function read(){
  try{
    const saved=JSON.parse(localStorage.getItem(key)||'{}')
    size.value=Math.min(28,Math.max(14,Number(saved.size)||18))
    night.value=!!saved.night
    progress.value=Number(saved.progress)||0
  }catch{}
  overflow=document.body.style.overflow
  document.body.style.overflow='hidden'
  reading.value=true
  await restore()
  page.value?.focus({preventScroll:true})
  window.addEventListener('pagehide',save)
}
function close(){
  if(!reading.value)return
  save()
  window.removeEventListener('pagehide',save)
  document.body.style.overflow=overflow
  reading.value=false
}
onBeforeUnmount(close)
const emit = defineEmits<{(e:'auth-expired'):void}>()
const sections = ref<string[]>([])
const stage = ref<{title:string;book:string;body:string}|null>(null)
const loading = ref(false)
const error = ref('')
async function open(stageView=false) {
  if (loading.value) return
  loading.value=true
  error.value=''
  try {
    if (stageView) stage.value=await request<{title:string;book:string;body:string}>('/books/stage')
    else sections.value=(await request<{sections:string[]}>('/books')).sections
  } catch(e) {
    if (e instanceof ApiError && e.status===401) emit('auth-expired')
    else error.value=(e as Error).message
  } finally { loading.value=false }
}
onMounted(()=>open())
</script>
<template>
  <view class="books">
    <view class="cover">
      <view><text class="label">工位藏书阁 / VOL. 01</text><text class="title">书中自有黄金屋</text><text>工位不动，偷偷翻一页。</text></view>
      <view class="shelf" aria-hidden="true"><view/><view/><view/><view/></view>
    </view>
    <view v-if="stage">
      <button class="back" @click="stage=null">← 返回分类</button>
      <text class="heading">{{stage.title}}</text>
      <button class="paper entrance book" @click="read">
        <text class="label">原创短篇 · 排版试读</text>
        <text class="name">{{stage.book}}</text>
        <text>打开阅读 ↗</text>
      </button>
      <view v-if="reading" class="reader" :class="{night}" role="dialog" aria-modal="true" :aria-label="stage.book" @keydown.esc="close">
        <view class="bar"><button @click="close">‹ 书架</button><text>试读 · {{stage.book}}</text><text>{{Math.round(progress*100)}}%</text></view>
        <component :is="'div'" ref="page" class="pages" @scroll="track" tabindex="0">
          <view class="prose" :style="{fontSize:size+'px'}">
            <text class="chapter">{{stage.book}}</text>
            <text v-for="(line,i) in stage.body.split(/\r?\n/).filter(l=>l.trim())" :key="i" class="para" selectable>{{line}}</text>
            <text class="end">✦　完　✦</text>
          </view>
        </component>
        <view class="bar tools">
          <button @click="night=!night">{{night?'日间':'夜间'}}</button>
          <button :disabled="size<=14" @click="size-=2;restore()" aria-label="减小字号">A−</button>
          <text>{{size}}</text>
          <button :disabled="size>=28" @click="size+=2;restore()" aria-label="增大字号">A＋</button>
          <button @click="progress=0;restore()">回顶部</button>
        </view>
      </view>
    </view>
    <view v-else>
      <text class="heading">馆内分类</text>
      <view v-if="loading" class="paper">正在翻目录…</view>
      <button v-else-if="error" class="paper" @click="open()">{{error}} · 点击重试</button>
      <button v-else-if="sections.length" class="paper entrance" @click="open(true)">
        <text class="label">01 / 分类</text><text class="name">{{sections[0]}}</text><text>进入分区 ↗</text>
      </button>
      <view v-else class="paper"><text class="name">书架还空着</text><text>新书正在路上，先给书签放个假。</text></view>
    </view>
  </view>
</template>
<style scoped>
.books{color:#69765a;font-size:13px;line-height:1.7}
.cover,.paper{background:#fffdf6;border:1px solid #e2e3d1;border-radius:18px;padding:26px;box-sizing:border-box}
.cover{display:flex;align-items:center;justify-content:space-between;background:linear-gradient(115deg,#f7efd7,#eeeddb);padding:36px 28px;color:#8b7850}
.label{font-size:10px;letter-spacing:1.5px;opacity:.85}
.title,.heading,.name{display:block;font-weight:650}
.title{font-size:clamp(21px,3vw,34px);margin:10px 0;color:#514938}
.shelf{display:flex;align-items:end;gap:5px;border-bottom:5px solid #b3a180;padding:0 14px}
.shelf>view{height:82px;width:21px;background:#a7b492;border-radius:4px 4px 0 0;box-shadow:inset 0 10px #ffffff34,inset 0 -10px #0000000c}
.shelf>view:nth-child(2){height:68px;background:#d3ae78}
.shelf>view:nth-child(3){height:92px;background:#b6a7c7}
.shelf>view:last-child{transform:rotate(-14deg);margin-left:11px;height:72px}
.heading,.books .back{margin:24px 0 14px;font-size:16px}
.books button{cursor:pointer;text-align:left;color:inherit;line-height:1.7;font-size:13px;margin-left:0}
.books button::after{border:0}
.books .back{background:transparent;padding:0;font-size:13px;width:fit-content}
.name{font-size:19px;margin-bottom:6px}
.entrance{width:100%;max-width:360px;border-left:6px solid #b0bd94}
.entrance:hover{background:#f1f4e7}
@media(max-width:600px){.cover{padding:24px 16px}.shelf{zoom:.58}.paper{padding:18px}}
.reader{position:fixed;inset:0;z-index:2200;display:flex;flex-direction:column;background:#fcf9ef;color:#37372f;padding:env(safe-area-inset-top) 0 env(safe-area-inset-bottom);box-sizing:border-box}
.reader.night{background:#202521;color:#d5d5c7}
.bar{display:flex;align-items:center;justify-content:space-between;padding:5px clamp(10px,4vw,42px);border-bottom:1px solid #92907838;font-size:12px}
.reader button{margin:0;padding:10px 8px;min-height:44px;background:transparent;font-size:14px}
.tools{border:0;border-top:1px solid #92907838;justify-content:center;gap:clamp(4px,3vw,28px)}
.pages{flex:1;min-height:0;overflow-y:auto;overscroll-behavior:contain;outline:none}
.prose{max-width:36em;margin:auto;line-height:1.95;overflow-wrap:anywhere;padding:28px clamp(19px,5vw,42px) 56px}
.chapter,.end{display:block;text-align:center;margin-bottom:1.6em}
.chapter{font-size:1.35em;font-weight:650}
.para{display:block;text-indent:2em;margin-bottom:.85em;user-select:text}
.end{margin-top:2em;opacity:.6}
</style>
