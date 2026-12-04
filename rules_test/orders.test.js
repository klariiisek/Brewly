// Objednávky: kód stolu, číslo z počítadla, otevřeno, stav jen o krok dopředu.
const { describe, it, before, beforeEach, after } = require('node:test');
const { assertSucceeds, assertFails } = require('@firebase/rules-unit-testing');
const {
  doc, getDoc, setDoc, updateDoc, deleteDoc, writeBatch, serverTimestamp,
} = require('firebase/firestore');
const { createEnv, seed, dbAs, todayKey, TABLE_CODE } = require('./helpers');

// Platná objednávka (každý test si v ní změní to, co zkouší).
function validOrder(overrides = {}) {
  return {
    number: 1,
    items: [{ productId: 'p1', name: 'Espresso', price: 55, quantity: 1 }],
    totalPrice: 55,
    tableNumber: 4,
    tableCode: TABLE_CODE,
    status: 'prijata',
    userId: 'klara',
    customerName: 'Klára',
    createdAt: serverTimestamp(),
    ...overrides,
  };
}

// Uloží objednávku stejně jako aplikace: spolu s počítadlem čísel
// (aplikace používá transakci, tady stačí hromadný zápis – pravidla
// kontrolují totéž).
// ID objednávky je „den_číslo“ – stejně jako v aplikaci.
function placeOrder(db, order, counter = { last: 1, day: todayKey() },
    orderId = `${counter.day}_${counter.last}`) {
  const batch = writeBatch(db);
  batch.set(doc(db, 'orderNumbers', 'today'), counter);
  batch.set(doc(db, 'orders', orderId), order);
  return batch.commit();
}

// ID první dnešní objednávky.
const firstOrderId = () => `${todayKey()}_1`;

describe('Objednávky', () => {
  let env;
  before(async () => { env = await createEnv(); });
  beforeEach(async () => { await env.clearFirestore(); await seed(env); });
  after(async () => { await env.cleanup(); });

  it('zákazník u stolu odešle platnou objednávku', async () => {
    await assertSucceeds(placeOrder(dbAs(env, 'klara'), validOrder()));
  });

  it('nepřihlášený NEobjedná', async () => {
    await assertFails(placeOrder(dbAs(env, null), validOrder()));
  });

  it('objednávka se špatným kódem stolu NEprojde', async () => {
    await assertFails(placeOrder(dbAs(env, 'klara'), validOrder({ tableCode: 'XXXXXX' })));
  });

  it('nikdo NEobjedná za někoho jiného', async () => {
    await assertFails(placeOrder(dbAs(env, 'klara'), validOrder({ userId: 'petr' })));
  });

  it('číslo objednávky musí pocházet z počítadla', async () => {
    await assertFails(placeOrder(dbAs(env, 'klara'), validOrder({ number: 99 })));
  });

  it('objednávka musí mít ID „den_číslo“ podle počítadla', async () => {
    await assertFails(placeOrder(dbAs(env, 'klara'), validOrder(), undefined, 'nahodne-id'));
    await assertFails(placeOrder(dbAs(env, 'klara'), validOrder(), undefined, `${todayKey()}_7`));
  });

  it('počítadlo samotné (bez objednávky) posunout NEjde', async () => {
    const db = dbAs(env, 'klara');
    // Ani první vytvoření, ani další zvýšení bez objednávky.
    await assertFails(setDoc(doc(db, 'orderNumbers', 'today'), { last: 1, day: todayKey() }));
    await assertSucceeds(placeOrder(db, validOrder()));
    await assertFails(setDoc(doc(db, 'orderNumbers', 'today'), { last: 2, day: todayKey() }));
    // S další objednávkou (číslo 2) to jde.
    await assertSucceeds(placeOrder(db, validOrder({ number: 2 }), { last: 2, day: todayKey() }));
  });

  it('počítadlo NEjde nastavit na jiný den', async () => {
    await assertFails(placeOrder(dbAs(env, 'klara'), validOrder(), { last: 1, day: 20200101 }));
  });

  it('objednávka NEmůže začít v jiném stavu než Přijata', async () => {
    await assertFails(placeOrder(dbAs(env, 'klara'), validOrder({ status: 'dokoncena' })));
  });

  it('objednávka NEsmí mít pole navíc ani nulovou cenu bez odměny', async () => {
    await assertFails(placeOrder(dbAs(env, 'klara'), validOrder({ sleva: 50 })));
    await assertFails(placeOrder(dbAs(env, 'klara'), validOrder({ totalPrice: 0 })));
  });

  it('odměna z razítkové karty musí stát správný počet razítek', async () => {
    const reward = { totalPrice: 0, rewardProductId: 'p1', rewardDiscount: 55 };
    await assertFails(placeOrder(dbAs(env, 'klara'), validOrder({ ...reward, rewardStamps: 3 })));
    await assertSucceeds(placeOrder(dbAs(env, 'klara'), validOrder({ ...reward, rewardStamps: 9 })));
  });

  it('když má podnik zavřeno, objednat NEjde', async () => {
    await env.clearFirestore();
    await seed(env, { isOpen: false });
    await assertFails(placeOrder(dbAs(env, 'klara'), validOrder()));
  });

  it('obsluha a admin NEobjednávají', async () => {
    await assertFails(placeOrder(dbAs(env, 'obsluha'), validOrder({ userId: 'obsluha' })));
    await assertFails(placeOrder(dbAs(env, 'admin'), validOrder({ userId: 'admin' })));
  });

  describe('existující objednávka', () => {
    beforeEach(async () => {
      await placeOrder(dbAs(env, 'klara'), validOrder());
    });

    it('zákazník vidí svou objednávku, cizí NE', async () => {
      await assertSucceeds(getDoc(doc(dbAs(env, 'klara'), 'orders', firstOrderId())));
      await assertFails(getDoc(doc(dbAs(env, 'petr'), 'orders', firstOrderId())));
    });

    it('obsluha posune stav o jeden krok', async () => {
      await assertSucceeds(updateDoc(doc(dbAs(env, 'obsluha'), 'orders', firstOrderId()), { status: 'pripravujeSe' }));
    });

    it('obsluha NEpřeskočí stav ani nezmění cenu', async () => {
      const db = dbAs(env, 'obsluha');
      await assertFails(updateDoc(doc(db, 'orders', firstOrderId()), { status: 'dokoncena' }));
      await assertFails(updateDoc(doc(db, 'orders', firstOrderId()), { totalPrice: 1 }));
    });

    it('zákazník si NEdokončí objednávku sám (razítka)', async () => {
      await assertFails(updateDoc(doc(dbAs(env, 'klara'), 'orders', firstOrderId()), { status: 'pripravujeSe' }));
    });

    it('objednávky NEjde smazat ani přepsat', async () => {
      await assertFails(deleteDoc(doc(dbAs(env, 'admin'), 'orders', firstOrderId())));
      await assertFails(setDoc(doc(dbAs(env, 'klara'), 'orders', firstOrderId()), validOrder({ totalPrice: 1 })));
    });
  });
});
