package com.example.bookstore.service;

import com.example.bookstore.model.Book;
import com.example.bookstore.repository.BookRepository;
import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import org.springframework.stereotype.Service;

import java.util.List;
import java.util.Optional;

@Service
public class BookService {

    private final BookRepository bookRepository;
    private final Counter booksCreatedCounter;
    private final Counter booksDeletedCounter;

    public BookService(BookRepository bookRepository, MeterRegistry meterRegistry) {
        this.bookRepository = bookRepository;
        this.booksCreatedCounter = meterRegistry.counter("bookstore.books.created");
        this.booksDeletedCounter = meterRegistry.counter("bookstore.books.deleted");
    }

    public List<Book> findAll() {
        return bookRepository.findAll();
    }

    public Optional<Book> findById(Long id) {
        return bookRepository.findById(id);
    }

    public Book create(Book book) {
        Book saved = bookRepository.save(book);
        booksCreatedCounter.increment();
        return saved;
    }

    public Optional<Book> update(Long id, Book bookDetails) {
        return bookRepository.findById(id).map(book -> {
            book.setTitle(bookDetails.getTitle());
            book.setAuthor(bookDetails.getAuthor());
            book.setIsbn(bookDetails.getIsbn());
            book.setPrice(bookDetails.getPrice());
            return bookRepository.save(book);
        });
    }

    public boolean delete(Long id) {
        return bookRepository.findById(id).map(book -> {
            bookRepository.delete(book);
            booksDeletedCounter.increment();
            return true;
        }).orElse(false);
    }
}
