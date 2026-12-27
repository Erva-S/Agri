const test = require('node:test')
const assert = require('node:assert/strict')
const {advance} = require('./voice-booking')

function interview(locale='en-IN') {
  const state={village:'Anand'}
  const catalog=async()=>[{code:'PUMP',name:'Water Pump',billing_unit:'per_day'}]
  return answer=>advance(state,locale,answer,catalog,Date.parse('2027-01-01T04:00:00Z'))
}

test('rejects impossible dates and past starts, allows correction and skip',async()=>{
  const ask=interview()
  await ask(null)
  await ask({SpeechResult:'three acres'})
  await ask({Digits:'1'})
  assert.match((await ask({Digits:'31022027'})).prompt,/What date/)
  await ask({SpeechResult:'today'})
  assert.match((await ask({Digits:'0900'})).prompt,/What date/)
  await ask({SpeechResult:'January 3rd, 2027'})
  await ask({Digits:'1430'})
  assert.match((await ask({Digits:'2'})).prompt,/Water Pump.*2 days/)
  assert.match((await ask({Digits:'2'})).prompt,/How many acres/)
  const skip=await ask({Digits:'0'})
  assert.ok(skip.done)
  assert.equal(skip.booking,undefined)
})

test('Hindi daily rental uses India time and requires explicit confirmation',async()=>{
  const ask=interview('hi-IN')
  await ask(null)
  await ask({SpeechResult:'२ एकड़'})
  await ask({Digits:'1'})
  await ask({SpeechResult:'कल'})
  await ask({SpeechResult:'सुबह 9 बजे'})
  const review=await ask({SpeechResult:'दो दिन'})
  assert.match(review.prompt,/2 दिन/)
  assert.equal(review.booking,undefined)
  const result=await ask({Digits:'1'})
  assert.equal(result.booking.requestedSlotStart,'2027-01-02T03:30:00.000Z')
  assert.equal(result.booking.requestedSlotEnd,'2027-01-04T03:30:00.000Z')
  assert.equal(result.booking.areaAcres,2)
})
