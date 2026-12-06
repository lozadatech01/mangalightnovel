export type BookOffer={edition_id:string;title:string;volume_number:number;format:"digital"|"print";item_net:number;unit_tax:number;shipping:number;offer_revision:number;max_qty:number;school_demo?:boolean};
export const price=(centavos:number)=>new Intl.NumberFormat("en-PH",{style:"currency",currency:"PHP"}).format(centavos/100);
export const pageNumber=(value?:string)=>value && /^[1-9]\d{0,4}$/.test(value)?Number(value):1;
