const works:Record<string,string>={
  "print/8ebe7bbd-3911-47d9-8958-5414ade9a89e": "/covers/a-map-of-quiet-stars.svg",
  "print/92af615b-14c2-43f1-90a3-313b26458550": "/covers/clockwork-post-office.svg",
  "print/d9ed7f37-8841-4316-067f-bcef5c5eec45": "/covers/night-harbor-chapbooks.svg",
  "print/a169d1e3-8b33-4c9e-af84-a0c07d2b27be": "/covers/the-glass-seed.svg",
  "print/6941f3f2-698e-42fa-97f0-5150f6651430": "/covers/the-last-ferry-bell.svg",
  "print/ad2bca26-4be6-9667-1a24-642932124f6f": "/covers/tide-clock.svg"
};
const editions:Record<string,string>={
  "ca9e46bf-a300-4478-af24-e069ec61f266": "/covers/a-map-of-quiet-stars.svg",
  "be3bff9e-0491-434f-b1be-26b40a3d5c79": "/covers/clockwork-post-office.svg",
  "1f7cf439-ac0d-48a0-a249-daab9b13f539": "/covers/night-harbor-chapbooks.svg",
  "4c02b7f6-1794-4e65-b45e-238073bb12df": "/covers/the-glass-seed.svg",
  "d053d053-b8d4-4d16-907e-9184f2ba5f79": "/covers/the-glass-seed.svg",
  "5d4020c8-8963-438a-a852-40dc9950e6f7": "/covers/the-last-ferry-bell.svg",
  "ee4874c4-e284-4fe2-84c2-c708516c166c": "/covers/the-last-ferry-bell.svg",
  "66ae2e12-3d1c-41cb-9774-13383a4657d3": "/covers/tide-clock.svg"
};
export function demoCover(title:{demo:boolean;work_id?:string;edition_id?:string}){return title.demo?(title.work_id?works[title.work_id]:undefined)??(title.edition_id?editions[title.edition_id]:undefined):undefined;}
