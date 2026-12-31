import { useState } from 'react'
import { Compass, Fuel, Navigation, ShieldCheck } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { Badge } from '@/components/ui/badge'
import { Card, CardContent } from '@/components/ui/card'
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog'
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select'
import { toast } from 'sonner'

type Option = {station_id:string;brand:string;name:string;address:string;lat:number;lon:number;distance_km:number;status:string;fuel:string;reason:string}
type Origin = {lat:number;lon:number;label:string}
const fuelOptions = ['92','95','98','100','ДТ']
function route(option:Option,origin:Origin){const start=`${origin.lat.toFixed(6)},${origin.lon.toFixed(6)}`,destination=`${option.lat.toFixed(6)},${option.lon.toFixed(6)}`;return /iPhone|iPad|iPod/i.test(navigator.userAgent)?`https://maps.apple.com/?saddr=${start}&daddr=${destination}&dirflg=d`:`https://yandex.ru/maps/?rtext=${start}~${destination}&rtt=auto`}
export function SmartSearch({paid,onPay,initialFuel,origin,onNeedOrigin}:{paid:boolean;onPay:()=>void;initialFuel:string;origin:Origin|null;onNeedOrigin:()=>void}){
 const [open,setOpen]=useState(false),[fuel,setFuel]=useState(initialFuel==='all'?'95':initialFuel),[loading,setLoading]=useState(false),[options,setOptions]=useState<Option[]|null>(null),[method,setMethod]=useState('')
 const find=async()=>{
  if(!paid){onPay();return}
  if(!origin){onNeedOrigin();toast.info('Сначала укажите точку отправления');return}
  setOpen(true);setLoading(true);setOptions(null)
  try{
   const response=await fetch('/api/recommendations',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({lat:origin.lat,lon:origin.lon,fuel})})
   if(response.status===402){setOpen(false);onPay();return}
   if(!response.ok)throw new Error('recommendations_unavailable')
   const data=await response.json();setOptions(data.options||[]);setMethod(data.method||'')
  }catch{toast.error('Не удалось подобрать АЗС. Попробуйте ещё раз.');setOptions([])}finally{setLoading(false)}
 }
 return <>
  <Button className="smart-trigger" onClick={find}><Compass/> Куда поехать{!paid&&<Badge variant="secondary">ПРО</Badge>}</Button>
  <Dialog open={open} onOpenChange={setOpen}><DialogContent className="smart-dialog"><DialogHeader><Badge>УМНЫЙ ПОИСК</Badge><DialogTitle>Три варианта от вашей точки</DialogTitle><DialogDescription>Старт: {origin?.label}. Сравниваем наличие нужного топлива, отметки об очереди и расстояние.</DialogDescription></DialogHeader>
   <div className="smart-fuel"><span><Fuel size={16}/> Топливо</span><Select value={fuel} onValueChange={value=>value&&setFuel(value)}><SelectTrigger aria-label="Марка топлива"><SelectValue/></SelectTrigger><SelectContent>{fuelOptions.map(item=><SelectItem value={item} key={item}>{item==='ДТ'?'ДТ':`АИ-${item}`}</SelectItem>)}</SelectContent></Select><Button variant="outline" onClick={find} disabled={loading}>Пересчитать</Button></div>
   {loading&&<p className="smart-note">Проверяем заправки от выбранной точки…</p>}
   {options&&!options.length&&<p className="smart-note">По выбранному топливу сейчас нет трёх подтверждённых вариантов рядом. Попробуйте другую марку или проверьте карту.</p>}
   {options?.map((item,index)=><Card className="smart-option" key={item.station_id}><CardContent><div className="smart-option-rank">{index+1}</div><div className="smart-option-info"><strong>{item.brand}</strong><small>{item.address} · {item.distance_km} км по прямой</small><p><ShieldCheck size={14}/>{item.reason}</p></div><Button size="sm" render={<a href={route(item,origin!)} target="_blank" rel="noreferrer"/>}><Navigation/> Маршрут</Button></CardContent></Card>)}
   {options&&<p className="smart-method">{method}</p>}
  </DialogContent></Dialog>
 </>
}
