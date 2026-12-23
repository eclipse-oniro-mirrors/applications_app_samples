/*
 * Copyright (C) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

// @ts-nocheck
export {};

// [Start ts_static_storage_properties]
class Constants {
  // 静态存储属性
  public static readonly MAX_VALUE: number = 100;
  public static readonly MIN_VALUE: number = 0;
  public static DEFAULT_TIMEOUT: number = 5000;

  // 静态属性可修改
  public static counter: number = 0;

  static increment(): void {
    Constants.counter++;
  }
}

// 静态属性通过类名访问
console.info(`${Constants.MAX_VALUE}`); // 100
console.info(`${Constants.MIN_VALUE}`); // 0
console.info(`${Constants.DEFAULT_TIMEOUT}`); // 5000

// 非只读静态属性可修改
Constants.increment();
console.info(`${Constants.counter}`); // 1

// 实例无法访问静态属性
let constants: Constants = new Constants();
console.info(`${constants.MAX_VALUE}`); // 编译错误
// [End ts_static_storage_properties]

// [Start ts_property_access_modifiers]
class BankAccount {
  // public：公开访问
  public accountNumber: string;

  // private：私有访问
  private balance: number;

  // protected：受保护访问
  protected ownerName: string;

  // readonly + private
  private readonly createdAt: Date;

  constructor(accountNumber: string, ownerName: string) {
    this.accountNumber = accountNumber;
    this.ownerName = ownerName;
    this.balance = 0;
    this.createdAt = new Date();
  }

  // 公开方法访问私有属性
  getBalance(): number {
    return this.balance;
  }

  deposit(amount: number): void {
    if (amount > 0) {
      this.balance += amount;
    }
  }

  withdraw(amount: number): boolean {
    if (amount > 0 && this.balance >= amount) {
      this.balance -= amount;
      return true;
    }
    return false;
  }

  // protected方法
  protected setOwnerName(name: string): void {
    this.ownerName = name;
  }
}

let account: BankAccount = new BankAccount('ACC-001', 'Alice');

// public可访问
console.info(`${account.accountNumber}`); // 'ACC-001'

// private不可访问
console.info(`${account.balance}`); // 编译错误

// protected不可访问
console.info(`${account.ownerName}`); // 编译错误

// 通过公开方法访问私有属性
account.deposit(100);
console.info(`${account.getBalance()}`); // 100

// 子类访问protected属性
class PremiumAccount extends BankAccount {
  updateOwner(newOwner: string): void {
    this.setOwnerName(newOwner); // 子类可访问protected方法
  }
}
// [End ts_property_access_modifiers]

// [Start ts_static_constants_class]
class MathConstants {
  public static readonly PI: number = 3.14159;
  public static readonly E: number = 2.71828;
  public static readonly GOLDEN_RATIO: number = 1.61803;

  static calculateCircleArea(radius: number): number {
    return MathConstants.PI * radius * radius;
  }

  static calculateCircleCircumference(radius: number): number {
    return 2 * MathConstants.PI * radius;
  }
}

// 静态属性通过类名访问
console.info(`${MathConstants.PI}`); // 3.14159
console.info(`${MathConstants.E}`); // 2.71828
console.info(`${MathConstants.GOLDEN_RATIO}`); // 1.61803

// 静态方法使用静态属性
let area: number = MathConstants.calculateCircleArea(5);
console.info(`${area}`); // ~78.54

// 实例无法访问静态属性
let mathConstants: MathConstants = new MathConstants();
console.info(`${mathConstants.PI}`); // 编译错误
// [End ts_static_constants_class]

// [Start ts_instance_property_independence]
class Student {
  public name: string;
  public age: number;
  public grade: string;

  constructor(name: string, age: number, grade: string) {
    this.name = name;
    this.age = age;
    this.grade = grade;
  }

  // 实例方法访问实例属性
  getInfo(): string {
    return `${this.name}, ${this.age} years old, grade ${this.grade}`;
  }

  // 实例方法修改实例属性
  setGrade(newGrade: string): void {
    this.grade = newGrade;
  }
}

let student1: Student = new Student('Alice', 15, 'A');
let student2: Student = new Student('Bob', 16, 'B');

// 实例属性通过实例访问
console.info(`${student1.name}`); // 'Alice'
console.info(`${student2.name}`); // 'Bob'

// 实例属性独立
student1.setGrade('A+');
console.info(`${student1.grade}`); // 'A+'
console.info(`${student2.grade}`); // 'B'（不受影响）

// 类名无法访问实例属性
console.info(`${Student.grade}`); // 编译错误：实例属性无法通过类名访问
// [End ts_instance_property_independence]

// [Start ts_property_inheritance]
class Parent {
  public publicProp: string = 'public';
  protected protectedProp: string = 'protected';
  private privateProp: string = 'private';

  getPrivateProp(): string {
    return this.privateProp;
  }
}

class Child extends Parent {
  // 新增属性
  public childProp: string = 'child';

  // 继承public属性
  getPublicFromParent(): string {
    return this.publicProp; // 可访问
  }

  // 继承protected属性
  getProtectedFromParent(): string {
    return this.protectedProp; // 可访问
  }

  // 无法继承private属性
  getPrivateFromParent(): string {
    return this.privateProp; // 编译错误
  }

  // 通过父类公开方法访问私有属性
  getParentPrivate(): string {
    return this.getPrivateProp(); // 可访问
  }

  // 覆盖父类属性（隐藏）
  public publicProp: string = 'child override';

  testOverride(): void {
    console.info(`${this.publicProp}`); // 'child override'
  }
}

let child: Child = new Child();

console.info(`${child.publicProp}`); // 'child override'
console.info(`${child.getProtectedFromParent()}`); // 'protected'（继承）
console.info(`${child.childProp}`); // 'child'
console.info(`${child.getParentPrivate()}`); // 'private'

// 属性继承总结：
// public：完全继承，可覆盖
// protected：继承，子类可访问
// private：不继承，子类不可直接访问
// [End ts_property_inheritance]

// ===== ts_index_signature_in_class =====
// [Start ts_index_signature_in_class]
class TsIsStringBooleanMap {
  [key: string]: boolean | ((s: string) => boolean);

  check(s: string): boolean {
    return (this[s] as boolean);
  }
}

let tsIsMap: TsIsStringBooleanMap = new TsIsStringBooleanMap();
tsIsMap['isActive'] = true;
tsIsMap['isDeleted'] = false;

console.info(`${tsIsMap['isActive']}`); // true
console.info(`${tsIsMap['isDeleted']}`); // false
// [End ts_index_signature_in_class]
