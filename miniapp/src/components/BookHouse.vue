<script setup lang="ts">
import { computed, ref, onMounted, onBeforeUnmount, nextTick } from 'vue'
import { request, ApiError, currentToken } from '../lib/api'
const props=defineProps<{accountId:string}>()
const reading=ref(false), night=ref(false), size=ref(18), progress=ref(0)
const page=ref<HTMLElement|null>(null)
type Book={id:string;title:string;pages:number}
const current=ref<Book|null>(null), body=ref(''), number=ref(1), picker=ref<HTMLInputElement|null>(null)
let key='',disposed=false
async function loadPage(book:Book,n:number){
  const data=await request<{body:string}>('/books/stage/'+book.id+'?page='+n)
  if(disposed)return
  body.value=data.body
  number.value=n
  current.value=book
}
async function turn(n:number){
  if(loading.value||!current.value)return
  loading.value=true
  error.value=''
  try{
    await loadPage(current.value,n)
    progress.value=0
    await restore()
    save()
  }catch(e){report(e)}finally{loading.value=false}
}
function report(e:unknown){
  if(disposed)return
  if(e instanceof ApiError&&e.status===401)emit('auth-expired')
  else error.value=(e as Error).message
}
async function upload(){
  const f=picker.value?.files?.[0]
  if(!f||loading.value)return
  picker.value!.value=''
  const token=currentToken()
  loading.value=true
  error.value=''
  try{
    const bytes=new Uint8Array(await f.arrayBuffer())
    let text:string
    if(bytes[0]===255&&bytes[1]===254)text=new TextDecoder('utf-16le').decode(bytes)
    else if(bytes[0]===254&&bytes[1]===255)text=new TextDecoder('utf-16be').decode(bytes)
    else try{text=new TextDecoder('utf-8',{fatal:true}).decode(bytes)}catch{text=new TextDecoder('gb18030').decode(bytes)}
    if(disposed||token!==currentToken())return
    const res=await fetch('/api/admin/books?title='+encodeURIComponent(f.name.replace(/\.txt$/i,'')),{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'text/plain;charset=utf-8'},body:text})
    if(disposed||token!==currentToken())return
    if(!res.ok)throw new ApiError((await res.json().catch(()=>({}))).error||'导入失败，请重试',res.status)
    const b:Book=await res.json()
    search.value=''
    if(stage.value)stage.value.books=[b,...stage.value.books.filter(x=>x.id!==b.id)]
  }catch(e){report(e)}finally{loading.value=false}
}
let overflow=''
function track(){
  const v=page.value
  if(!v)return
  progress.value=v.scrollHeight<=v.clientHeight?1:v.scrollTop/(v.scrollHeight-v.clientHeight)
}
function save(){
  try{localStorage.setItem(key,JSON.stringify({page:number.value,size:size.value,night:night.value,progress:progress.value}))}catch{}
}
async function restore(){
  await nextTick()
  const v=page.value
  if(v)v.scrollTop=progress.value*(v.scrollHeight-v.clientHeight)
}
async function read(book:Book){
  if(loading.value)return
  key='books:'+book.id+':'+props.accountId
  let n=1
  progress.value=0
  error.value=''
  try{
    const saved=JSON.parse(localStorage.getItem(key)||'{}')
    n=Math.min(book.pages,Math.max(1,Number(saved.page)||1))
    size.value=Math.min(28,Math.max(14,Number(saved.size)||18))
    night.value=!!saved.night
    progress.value=Number(saved.progress)||0
  }catch{}
  loading.value=true
  try{await loadPage(book,n)}catch(e){report(e);return}finally{loading.value=false}
  if(disposed)return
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
onBeforeUnmount(()=>{disposed=true;close()})
const emit = defineEmits<{(e:'auth-expired'):void}>()
const sections = ref<string[]>([])
const stage = ref<{title:string;books:Book[];can_import:boolean}|null>(null)
const loading = ref(false)
const error = ref('')
const search=ref('')
const searchField=ref<HTMLInputElement|null>(null)
function clearSearch(){
  search.value=''
  searchField.value?.focus()
}
const visibleBooks=computed(()=>{
  const q=search.value.trim().toLowerCase()
  return stage.value?.books.filter(book=>book.title.toLowerCase().includes(q))||[]
})
const deleting=ref<Book|null>(null)
const dialog=ref<HTMLDialogElement|null>(null)
function askDelete(book:Book){
  deleting.value=book
  error.value=''
  dialog.value?.showModal()
}
async function removeBook(){
  const book=deleting.value
  if(!book||loading.value||!stage.value?.can_import)return
  loading.value=true
  error.value=''
  try{
    await request('/admin/books/'+encodeURIComponent(book.id)+'/delete','POST',{})
  }catch(e){
    if(!(e instanceof ApiError&&e.status===404)){report(e);return}
  }finally{loading.value=false}
  if(disposed)return
  stage.value.books=stage.value.books.filter(b=>b.id!==book.id)
  if(current.value?.id===book.id){current.value=null;body.value=''}
  try{localStorage.removeItem('books:'+book.id+':'+props.accountId)}catch{}
  dialog.value?.close()
}
async function open(stageView=false) {
  if (loading.value) return
  loading.value=true
  error.value=''
  try {
    if (stageView) stage.value=await request<{title:string;books:Book[];can_import:boolean}>('/books/stage')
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
      <button class="back" @click="stage=null;search=''" :disabled="loading">← 返回分类</button>
      <text class="heading">{{stage.title}}</text>
      <view v-if="stage.can_import" class="import">
        <component :is="'input'" type="file" accept=".txt,text/plain" hidden ref="picker" @change="upload"/>
        <button :disabled="loading" @click="picker?.click()">＋ 导入 TXT</button>
        <text>选中即上架，分区成员可阅读</text>
      </view>
      <view class="search" role="search">
        <view class="glass" aria-hidden="true"/>
        <component :is="'input'" ref="searchField" class="book-query" type="search" enterkeyhint="search" autocomplete="off"
          :value="search" @input="search=$event.target.value" @keydown.esc="clearSearch" placeholder="搜索书架中的书名" aria-label="搜索书名"/>
        <button v-if="search" class="reset-search" aria-label="清空搜索" @click="clearSearch"><text>×</text></button>
        <text class="book-count" aria-live="polite">{{search.trim()?'找到 ':'共 '}}{{visibleBooks.length}} 本</text>
      </view>
      <view v-if="!visibleBooks.length" class="empty">没找到这本书，换个关键词试试。</view>
      <text v-if="loading">正在加载…</text>
      <text v-if="error&&!reading" role="alert">{{error}}</text>
      <view v-for="book in visibleBooks" :key="book.id" class="book-row">
      <button class="paper entrance book" :disabled="loading" @click="read(book)">
        <text class="label">{{book.id==='last-bus'?'原创短篇 · 排版试读':'TXT · '+book.pages+' 页'}}</text>
        <text class="name">{{book.title}}</text>
        <text>打开阅读 ↗</text>
      </button>
      <button v-if="stage.can_import&&book.id!=='last-bus'" class="remove" :aria-label="'删除 '+book.title" :disabled="loading" @click="askDelete(book)">删除</button>
      </view>
      <component v-if="stage.can_import" :is="'dialog'" ref="dialog" class="delete-dialog" aria-labelledby="delete-title" @cancel="loading&&$event.preventDefault()" @close="deleting=null">
        <text id="delete-title" class="name">删除这本书？</text>
        <text class="book-title">{{deleting?.title}}</text>
        <text>将从所有分区成员的书架移除，删除后无法撤销。</text>
        <text v-if="error" role="alert">{{error}}</text>
        <view class="choices">
          <component :is="'button'" class="keep" :disabled="loading" @click="dialog?.close()">取消</component>
          <component :is="'button'" class="destroy" :disabled="loading" @click="removeBook">{{loading?'删除中…':'确认删除'}}</component>
        </view>
      </component>
      <view v-if="reading&&current" class="reader" :class="{night}" role="dialog" aria-modal="true" :aria-label="current.title" @keydown.esc="close">
        <view class="bar"><button @click="close">‹ 书架</button><text>{{current.title}}</text><text>{{Math.round((number-1+progress)*100/current.pages)}}%</text></view>
        <component :is="'div'" ref="page" class="pages" @scroll="track" tabindex="0">
          <view class="prose" :style="{fontSize:size+'px'}">
            <text v-if="number===1" class="chapter">{{current.title}}</text>
            <text v-for="(line,i) in body.split(/\r?\n/).filter(l=>l.trim())" :key="i"  :class="/^(第[零〇一二三四五六七八九十百千万两0-9]+[章节回卷部]|序章|尾声|番外|chapter\s+\d+)/i.test(line)&&line.length<65?'chapter':'para'" selectable>{{line}}</text>
            <text v-if="number===current.pages" class="end">✦　完　✦</text>
          </view>
        </component>
        <text v-if="error" role="alert">{{error}}</text>
        <view class="bar" v-if="current.pages>1">
          <button :disabled="loading||number===1" @click="turn(number-1)">上一页</button>
          <text>{{number}} / {{current.pages}}</text>
          <button :disabled="loading||number===current.pages" @click="turn(number+1)">下一页</button>
        </view>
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
.import{display:flex;align-items:center;gap:12px;margin-bottom:18px;font-size:11px;flex-wrap:wrap}
.import button{background:#e7eed8;color:#5d7448;margin:0;padding:12px 16px;border-radius:10px}
.book{margin-bottom:12px;overflow-wrap:anywhere;white-space:normal}
.bar>text:first-of-type{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.bar>*{flex-shrink:0}.bar>text:first-of-type{flex-shrink:1}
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
.search,.book-row,.choices{display:flex;gap:12px;align-items:center}
.search{
  width:100%;max-width:460px;height:52px;box-sizing:border-box;
  margin:16px 0 20px;padding:0 12px 0 18px;gap:0;
  background:#fffef9;border:1px solid #d9dfcd;border-radius:16px;
  box-shadow:0 3px 10px #494f3210;transition:border-color .15s,box-shadow .15s
}
.search:focus-within{border-color:#8da36e;box-shadow:0 0 0 3px #a1b98230}
.glass{position:relative;width:12px;height:12px;border:1.8px solid currentColor;border-radius:50%;color:#869972;flex:none;margin:-3px 14px 0 0}
.glass::after{content:"";position:absolute;right:-6px;bottom:-3px;width:8px;height:2px;border-radius:2px;background:currentColor;transform:rotate(45deg)}
.book-query{flex:1;width:0;min-width:0;height:44px;padding:0 3px;outline:none;border:0;background:transparent;color:#394630;line-height:1.5;font-family:inherit;font-size:16px;caret-color:#68804e;appearance:none}
.book-query::placeholder{color:#919882;font-size:14px}
.book-query::-webkit-search-cancel-button{display:none}
.books .reset-search{flex:none;display:flex;align-items:center;justify-content:center;margin:0;padding:0;width:40px;height:44px;background:transparent}
.reset-search>text{border-radius:50%;width:21px;height:21px;line-height:20px;text-align:center;font-size:17px;color:#627156;background:#edf0e6}
.book-count{flex:none;padding:4px 10px;border-radius:20px;background:#edf2e4;color:#60744d;font-size:11px;white-space:nowrap;font-variant-numeric:tabular-nums}
.books .remove,.choices>*{padding:10px 14px;border:0;border-radius:10px;cursor:pointer;margin:0;background:#e9eedf;color:#627653;font:inherit}
.books .remove,.choices .destroy{color:#974b39;background:#f7e6df}
.book-row{max-width:460px;margin-bottom:12px}
.book-row .book{flex:1;min-width:0;margin:0}
.empty{padding:28px 12px;max-width:460px;box-sizing:border-box;text-align:center;border:1px dashed #cfd8c1;border-radius:16px;color:#778567}
.delete-dialog{width:min(360px,90vw);box-sizing:border-box;padding:24px;border-radius:18px;border:0;color:#59654f;background:#fffdf6}
.delete-dialog::backdrop{background:#20271d80}
.book-title{display:block;overflow-wrap:anywhere;padding:12px;background:#eeefdf;margin:12px 0;border-radius:8px}
.choices{justify-content:flex-end;margin-top:18px}
</style>
