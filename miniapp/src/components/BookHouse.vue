<script setup lang="ts">
import { ref, onMounted } from 'vue'
import { request, ApiError } from '../lib/api'
const emit = defineEmits<{(e:'auth-expired'):void}>()
const sections = ref<string[]>([])
const stage = ref<{title:string;message:string}|null>(null)
const loading = ref(false)
const error = ref('')
async function open(stageView=false) {
  if (loading.value) return
  loading.value=true
  error.value=''
  try {
    if (stageView) stage.value=await request<{title:string;message:string}>('/books/stage')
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
      <view class="paper"><text class="name">{{stage.title}}</text><text>{{stage.message}}</text></view>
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
</style>
