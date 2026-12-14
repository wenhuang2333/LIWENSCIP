///|
pub struct Counter {
  mut value : Int
}

///|
pub fn Counter::new(initial : Int) -> Counter {
  { value: initial }
}

///|
pub fn Counter::inc(self : Counter, delta : Int) -> Int {
  self.value += delta
  self.value
}
